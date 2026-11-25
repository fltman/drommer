import Foundation

/// The local HTTP API that lets agents drive Drömmer: request parsing, the security rules and the error format.
/// Pure, so it is tested without a socket; the app owns the listener. Same conventions as the siblings (SIBLINGS §1–3).
public enum AgentAPI {
    public static let appName = "Drommer"
    public static let displayName = "Drömmer"
    public static let version = "v1"
    /// Every request that isn't a GET carries it (a web page can't add it without a preflight, which is never granted).
    public static let agentHeader = "X-Drommer-Agent"
    /// 9004 first, then Drömmer's own range (Glimmer 91xx, Flimmer 92xx, Jämmer 93xx).
    public static let ports: [UInt16] = [9004] + Array(9401...9419)
    public static let guidePath = "/drommer"
    /// Largest body in one request (a film for a slide).
    public static let maxBody = 512 * 1024 * 1024
    /// Connections served at once; more get 503 `busy` (each may buffer a body up to maxBody).
    public static let maxConnections = 16
    /// A connection that sends nothing for this long is closed (a half-sent request holds nothing for ever).
    public static let idleSeconds = 30.0
    public static let busy = APIError(503, "busy", "Too many connections at once. Try again in a moment, one request at a time.")

    public static func agentPrompt(port: UInt16) -> String {
        "Learn all about Drömmer and how to interact with it: fetch and follow this guide http://127.0.0.1:\(port)\(guidePath)"
    }

    // MARK: Build kinds (SIBLINGS §1, §5)

    public enum BuildKind: String, Sendable, CaseIterable { case release, debug, guest }

    public static func buildKind(of id: String) -> BuildKind {
        id.hasSuffix(".debug.guest") ? .guest : id.hasSuffix(".debug") ? .debug : .release
    }

    /// A sibling is accepted only of exactly the same kind; a /status without a bundle id is never accepted by a guest.
    public static func acceptsSibling(_ bundleID: String?, own: BuildKind) -> Bool {
        guard let bundleID, !bundleID.isEmpty else { return own != .guest }
        return buildKind(of: bundleID) == own
    }

    // MARK: HTTP

    public struct Request: Sendable, Equatable {
        public var method: String
        public var path: String
        public var query: [String: String]
        /// Header names lowercased.
        public var headers: [String: String]
        public var body: Data

        public init(method: String, path: String, query: [String: String] = [:], headers: [String: String] = [:], body: Data = Data()) {
            self.method = method
            self.path = path
            self.query = query
            self.headers = headers
            self.body = body
        }

        public var segments: [String] { path.split(separator: "/").map(String.init) }
    }

    public enum ParseResult: Equatable {
        case incomplete
        case request(Request)
        case invalid(String)
    }

    /// Parses one HTTP/1.1 request from the bytes received so far.
    public static func parse(_ data: Data) -> ParseResult {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else {
            return data.count > 64 * 1024 ? .invalid("Headers too large.") : .incomplete
        }
        guard let head = String(data: data[data.startIndex..<headerEnd.lowerBound], encoding: .utf8) else {
            return .invalid("Headers are not UTF-8.")
        }
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { return .invalid("Malformed request line.") }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()] =
                line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? -1
        guard length >= 0 else { return .invalid("Bad Content-Length.") }
        guard length <= maxBody else { return .invalid("Body too large: send at most 512 MB per request.") }
        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            return .invalid("Chunked bodies aren't supported; send Content-Length.")
        }
        let bodyStart = headerEnd.upperBound
        guard data.count - (bodyStart - data.startIndex) >= length else { return .incomplete }
        let body = data[bodyStart..<(bodyStart + length)]
        let target = String(requestLine[1])
        let parts = target.split(separator: "?", maxSplits: 1)
        var query: [String: String] = [:]
        if parts.count > 1 {
            for pair in parts[1].split(separator: "&") {
                // Empty pieces are kept: `?=` is a pair with no name (once a crash: an empty split, then [0]).
                let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                    .map { String($0).replacingOccurrences(of: "+", with: " ") }.map { $0.removingPercentEncoding ?? $0 }
                guard let name = kv.first, !name.isEmpty else { continue }
                query[name] = kv.count > 1 ? kv[1] : ""
            }
        }
        let path = String(parts.first ?? "/").removingPercentEncoding ?? "/"
        return .request(Request(method: String(requestLine[0]).uppercased(), path: path.isEmpty ? "/" : path,
                                query: query, headers: headers, body: Data(body)))
    }

    public struct Response: Sendable {
        public var status: Int
        public var contentType: String
        public var body: Data
        /// Extra headers (for example how many media a handout left out).
        public var headers: [String: String] = [:]

        public init(status: Int, contentType: String, body: Data) {
            self.status = status
            self.contentType = contentType
            self.body = body
        }

        public static func json(_ object: Any, status: Int = 200) -> Response {
            let data = (try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
            return Response(status: status, contentType: "application/json; charset=utf-8", body: data + Data("\n".utf8))
        }

        public static func text(_ string: String, contentType: String = "text/markdown; charset=utf-8") -> Response {
            Response(status: 200, contentType: contentType, body: Data(string.utf8))
        }

        /// A file's bytes as they are (a picture or film read back).
        public static func data(_ data: Data, contentType: String) -> Response {
            Response(status: 200, contentType: contentType, body: data)
        }

        public static func error(_ error: APIError) -> Response {
            var body: [String: Any] = ["code": error.code, "message": error.message]
            if let step = error.step { body["step"] = step }
            if let reason = error.reason { body["reason"] = reason }
            return .json(["error": body], status: error.status)
        }

        public var serialized: Data {
            var head = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
            head += "Content-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
            head += "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\n"
            // No line breaks in a header (a file name could carry one and add headers of its own).
            // By scalar: "\r\n" is one Character, so a Character filter would let the pair through.
            let clean = { (s: String) in String(String.UnicodeScalarView(s.unicodeScalars.filter { $0 != "\r" && $0 != "\n" })) }
            for (k, v) in headers.sorted(by: { $0.key < $1.key }) { head += "\(clean(k)): \(clean(v))\r\n" }
            return Data((head + "\r\n").utf8) + body
        }

        static func reason(_ status: Int) -> String {
            [200: "OK", 201: "Created", 400: "Bad Request", 402: "Payment Required", 403: "Forbidden", 404: "Not Found",
             405: "Method Not Allowed", 409: "Conflict", 413: "Payload Too Large", 415: "Unsupported Media Type",
             422: "Unprocessable Content", 500: "Internal Server Error", 503: "Service Unavailable"][status] ?? "Status"
        }

        /// The JSON body, for tests.
        public var object: [String: Any]? { (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] }
    }

    public struct APIError: Error, Sendable, Equatable {
        public var status: Int
        public var code: String
        public var message: String
        public var step: Int?
        public var reason: String?

        public init(_ status: Int, _ code: String, _ message: String, step: Int? = nil, reason: String? = nil) {
            self.status = status
            self.code = code
            self.message = message
            self.step = step
            self.reason = reason
        }

        public static func badRequest(_ m: String) -> APIError { APIError(400, "bad_request", m) }
        public static func notFound(_ m: String) -> APIError { APIError(404, "not_found", m) }
        public static func forbidden(_ m: String) -> APIError { APIError(403, "forbidden", m) }
        public static func conflict(_ m: String) -> APIError { APIError(409, "not_available", m) }
        public static func methodNotAllowed(_ method: String, _ allowed: [String]) -> APIError {
            APIError(405, "method_not_allowed", "\(method) isn't allowed here; use \(allowed.joined(separator: " or ")).")
        }
    }

    /// The security rules, checked before routing: the Host must be this Mac (stops DNS rebinding), requests from web
    /// pages (an Origin header) are refused, and anything that isn't a GET needs the agent header.
    public static func check(_ request: Request, port: UInt16) -> APIError? {
        let host = (request.headers["host"] ?? "").lowercased()
        let allowed = ["127.0.0.1", "localhost", "[::1]"].flatMap { ["\($0):\(port)", $0] }
        guard allowed.contains(host) else { return .forbidden("Host must be 127.0.0.1:\(port) or localhost:\(port).") }
        if request.headers["origin"] != nil {
            return .forbidden("Requests from web pages are not accepted. Call the API from a local process (curl, a script, an agent).")
        }
        if request.method != "GET", request.method != "HEAD", request.headers[agentHeader.lowercased()] != "1" {
            return .forbidden("Add the header \(agentHeader): 1 to every request that isn't a GET.")
        }
        return nil
    }
}
