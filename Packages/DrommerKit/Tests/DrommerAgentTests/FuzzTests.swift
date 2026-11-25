import DrommerCore
import Foundation
import Testing
@testable import DrommerAgent

/// A fixed-seed generator: a failing case is the same case on the next run.
struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Values an agent could send by mistake or on purpose: wrong types, deep nesting, huge strings, stray keys.
enum Junk {
    static let keys = ["title", "id", "after", "before", "fields", "kind", "x", "rationale", "op", "params", "steps", "command", "step", "allowPaid", ""]
    static let strings = ["", "\u{202E}evil", "\u{0}", "../../etc/passwd", "slide_add", "😀👨‍👩‍👧", "%00", "\r\nX-Injected: 1", "null", "{}"]

    static func value(_ g: inout SplitMix, depth: Int = 0) -> Any {
        switch Int.random(in: 0..<(depth > 3 ? 6 : 8), using: &g) {
        case 0: return NSNull()
        case 1: return Bool.random(using: &g)
        case 2: return [0, -1, 1, Int.max, Int.min, 999_999_999_999_999].randomElement(using: &g)!
        case 3: return [0.5, -1e300, 1e300, 3.0, -0.0].randomElement(using: &g)!
        case 4: return String(repeating: "x", count: [0, 1, 36, 500, 5000, 70_000].randomElement(using: &g)!)
        case 5: return strings.randomElement(using: &g)!
        case 6: return (0..<Int.random(in: 0...4, using: &g)).map { _ in value(&g, depth: depth + 1) }
        default:
            var d: [String: Any] = [:]
            for _ in 0..<Int.random(in: 0...4, using: &g) { d[keys.randomElement(using: &g)!] = value(&g, depth: depth + 1) }
            return d
        }
    }

    /// A value the schema accepts (ids are well-formed but usually point at nothing).
    static func valid(_ s: Schema, _ g: inout SplitMix, ids: [String] = []) -> Any {
        switch s {
        case .string(let t):
            if let a = t.allowed { return a.randomElement(using: &g)! }
            if t.minLength == 36 { return ids.randomElement(using: &g) ?? UUID().uuidString }
            return String(repeating: "a", count: Int.random(in: max(t.minLength, 0)...max(t.minLength, min(t.maxLength, 12)), using: &g))
        case .integer(let i):
            return Int.random(in: i.minimum...max(i.minimum, min(i.maximum, i.minimum + 50)), using: &g)
        case .boolean:
            return Bool.random(using: &g)
        case .array(_, let items, let minItems, let maxItems):
            return (0..<Int.random(in: minItems...max(minItems, min(maxItems, 3)), using: &g)).map { _ in valid(items, &g, ids: ids) }
        case .object(let o):
            var d: [String: Any] = [:]
            var props = o.properties
            var required = o.required
            if let b = o.byType, let c = b.cases.randomElement(using: &g) {
                d[b.key] = c.value
                props += c.properties
                required += c.required
            }
            for p in props where required.contains(p.name) || Bool.random(using: &g) {
                if p.name == o.byType?.key { continue }
                if p.name == "before", d["after"] != nil { continue }   // the documented "after or before, not both"
                d[p.name] = valid(p.schema, &g, ids: ids)
            }
            return d
        }
    }

    /// One change to a valid value: a wrong type, a stray key, an overlong string or an out-of-range number.
    static func mutate(_ v: Any, _ g: inout SplitMix) -> Any {
        if var d = v as? [String: Any] {
            if d.isEmpty || Int.random(in: 0..<3, using: &g) == 0 {
                d["stray_\(Int.random(in: 0..<1000, using: &g))"] = value(&g)
            } else {
                let k = d.keys.sorted().randomElement(using: &g)!
                d[k] = Bool.random(using: &g) ? value(&g) : mutate(d[k]!, &g)
            }
            return d
        }
        if let s = v as? String { return s + String(repeating: "y", count: 200_000) }
        if v is NSNumber { return [Int.max, Int.min, -1, 1e300].randomElement(using: &g)! as Any }
        return value(&g)
    }
}

@MainActor
@Suite struct FuzzTests {
    let headers = ["host": "127.0.0.1:9004", "x-drommer-agent": "1", "content-type": "application/json"]
    static let statuses: Set<Int> = [200, 201, 202, 400, 402, 403, 404, 405, 409, 413, 415, 422]

    /// Every answer is a known status, and every refusal is {error:{code,message}}.
    func expectWellFormed(_ r: AgentAPI.Response, _ context: @autoclosure () -> String) {
        #expect(Self.statuses.contains(r.status), "status \(r.status) for \(context())")
        guard r.status >= 400 else { return }
        let obj = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any]
        let e = obj?["error"] as? [String: Any]
        #expect((e?["code"] as? String)?.isEmpty == false && (e?["message"] as? String)?.isEmpty == false,
                "refusal without {error:{code,message}} for \(context())")
    }

    func request(_ method: String, _ path: String, body: Data) -> AgentAPI.Request {
        AgentAPI.Request(method: method, path: path, headers: headers, body: body)
    }

    func data(_ v: Any) -> Data { (try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed])) ?? Data() }

    // MARK: The parser

    @Test func queryPairsWithoutAName() {
        // `?=` once crashed the app (an empty split, then [0]).
        for target in ["/api/v1/status?=", "/api/v1/status?a=1&=", "/api/v1/status?==", "/api/v1/status?&&", "/api/v1/status?=x"] {
            let raw = Data("GET \(target) HTTP/1.1\r\nHost: 127.0.0.1:9004\r\n\r\n".utf8)
            guard case .request = AgentAPI.parse(raw) else { Issue.record("\(target) wasn't parsed"); continue }
        }
    }

    @Test func randomBytesNeverCrashTheParser() {
        var g = SplitMix(state: 1)
        for _ in 0..<5000 {
            let n = Int.random(in: 0..<600, using: &g)
            var bytes = (0..<n).map { _ in UInt8.random(in: 0...255, using: &g) }
            if Bool.random(using: &g) { bytes += Array("\r\n\r\n".utf8) }
            _ = AgentAPI.parse(Data(bytes))
        }
    }

    @Test func mangledRequestsNeverCrashTheParser() {
        var g = SplitMix(state: 2)
        let pieces = ["=", "&", "%", "%zz", "%00", "+", "?", "/", "a", "..", "%2e%2e", " ", "\t", "é", "#"]
        let methods = ["GET", "POST", "get", "", "G\u{0}T", "DELETE", String(repeating: "P", count: 300)]
        let lengths = ["0", "5", "-1", "abc", "99999999999999999999", "536870913", " 3 ", "0x10", ""]
        for _ in 0..<5000 {
            let target = "/" + (0..<Int.random(in: 0...12, using: &g)).map { _ in pieces.randomElement(using: &g)! }.joined()
            var head = "\(methods.randomElement(using: &g)!) \(target) HTTP/1.1\r\nHost: 127.0.0.1:9004\r\n"
            if Bool.random(using: &g) { head += "Content-Length: \(lengths.randomElement(using: &g)!)\r\n" }
            if Int.random(in: 0..<5, using: &g) == 0 { head += "Transfer-Encoding: chunked\r\n" }
            if Int.random(in: 0..<5, using: &g) == 0 { head += "NoColonHere\r\n:\r\n" }
            let body = String(repeating: "x", count: Int.random(in: 0..<8, using: &g))
            if case .request(let r) = AgentAPI.parse(Data((head + "\r\n" + body).utf8)) {
                _ = AgentAPI.check(r, port: 9004)
            }
        }
    }

    @Test func oversizedHeadersAndBodiesAreRefused() {
        let huge = Data(("GET / HTTP/1.1\r\nX: " + String(repeating: "a", count: 70_000)).utf8)
        #expect(AgentAPI.parse(huge) == .invalid("Headers too large."))
        let big = Data("POST /api/v1/documents HTTP/1.1\r\nContent-Length: \(AgentAPI.maxBody + 1)\r\n\r\n".utf8)
        guard case .invalid(let m) = AgentAPI.parse(big) else { Issue.record("a body over the limit wasn't refused"); return }
        #expect(m.contains("too large"))
    }

    @Test func headersCarryNoLineBreaks() {
        var r = AgentAPI.Response.data(Data("x".utf8), contentType: "text/plain")
        r.headers["Content-Disposition"] = "attachment; filename=\"a\r\nSet-Cookie: x=1\""
        let head = String(decoding: r.serialized, as: UTF8.self)
        #expect(!head.contains("\r\nSet-Cookie"))
        #expect(AgentAPI.Response.error(AgentAPI.busy).serialized.starts(with: Data("HTTP/1.1 503 Service Unavailable".utf8)))
    }

    // MARK: Bodies

    @Test func deepJSONIsRefusedNotCrashed() {
        let c = Client()
        let id = c.newTalk()
        for depth in [600, 20_000] {
            let deep = Data((String(repeating: "[", count: depth) + String(repeating: "]", count: depth)).utf8)
            let r = AgentRouter.route(request("POST", "/api/v1/documents/\(id)/steps", body: deep), port: 9004, host: c.host)
            expectWellFormed(r, "depth \(depth)")
            #expect(r.status == 400)
            let nested = Data(("{\"steps\":[{\"op\":\"slide_add\",\"params\":" + String(repeating: "{\"fields\":", count: 400) + "{}" + String(repeating: "}", count: 400) + "}]}").utf8)
            let r2 = AgentRouter.route(request("POST", "/api/v1/documents/\(id)/steps", body: nested), port: 9004, host: c.host)
            expectWellFormed(r2, "nested params")
            #expect(r2.status == 400)
        }
    }

    @Test func randomBodiesOnEveryRoute() {
        let c = Client()
        let id = c.newTalk()
        var g = SplitMix(state: 3)
        let paths = ["/", "/api/v1/status", "/api/v1/operations", "/api/v1/requirements", "/api/v1/presentation",
                     "/api/v1/presentation/commands", "/api/v1/library", "/api/v1/documents", "/api/v1/documents/\(id)",
                     "/api/v1/documents/\(id)/steps", "/api/v1/documents/\(id)/undo", "/api/v1/documents/\(id)/redo",
                     "/api/v1/documents/\(id)/captions-transcription", "/api/v1/documents/\(id)/image-generation",
                     "/api/v1/documents/\(id)/image-description", "/api/v1/documents/\(id)/library-slides",
                     "/api/v1/documents/\(id)/handout", "/api/v1/documents/\(id)/media", "/api/v1/jobs/job-nope",
                     "/api/v1/jobs/job-nope/result", "/api/v1/documents/nope/steps", "/api/v1/../../etc/passwd", "/drommer"]
        let methods = ["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"]
        for i in 0..<3000 {
            let path = paths.randomElement(using: &g)!
            let method = methods.randomElement(using: &g)!
            let body: Data = switch Int.random(in: 0..<4, using: &g) {
            case 0: Data()
            case 1: Data((0..<Int.random(in: 1..<300, using: &g)).map { _ in UInt8.random(in: 0...255, using: &g) })
            default: data(Junk.value(&g))
            }
            let r = AgentRouter.route(request(method, path, body: body), port: 9004, host: c.host)
            expectWellFormed(r, "#\(i) \(method) \(path)")
        }
    }

    // MARK: The closed schema

    /// Each step op gets valid params, then mutated ones: a 200 always means the params pass the schema, and a stray
    /// key is always refused by its name.
    @Test func stepsHoldTheClosedSchema() {
        let c = Client()
        let id = c.newTalk()
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["fields": ["title": "One"]]],
                                                                         ["op": "slide_add", "params": ["fields": ["title": "Two"]]]]])
        var g = SplitMix(state: 4)
        var accepted = 0
        for round in 0..<12 {
            for op in Operations.all {
                let ids = c.host.docs.first?.talk.slides.map(\.id.uuidString) ?? []
                let good = Junk.valid(op.params, &g, ids: ids)
                let params = round == 0 ? good : Junk.mutate(good, &g)
                let body = data(["steps": [["op": op.name, "params": params]]])
                let r = AgentRouter.route(request("POST", "/api/v1/documents/\(id)/steps", body: body), port: 9004, host: c.host)
                expectWellFormed(r, "\(op.name) round \(round)")
                if r.status == 200 {
                    accepted += 1
                    #expect(throws: Never.self, "\(op.name) accepted params its schema refuses") { try op.params.check(params, topLevel: true) }
                }
                if let d = params as? [String: Any], let stray = d.keys.first(where: { $0.hasPrefix("stray_") }) {
                    #expect(r.status == 400, "\(op.name) took a stray key")
                    #expect(String(decoding: r.body, as: UTF8.self).contains(stray), "\(op.name) didn't name the stray key")
                }
            }
        }
        #expect(accepted >= Operations.all.count / 2, "the generator should mostly make acceptable first rounds (\(accepted))")
    }

    @Test func endpointsHoldTheClosedSchema() {
        let c = Client()
        let id = c.newTalk()
        var g = SplitMix(state: 5)
        for _ in 0..<8 {
            for op in Operations.endpoints {
                guard let call = op.call else { continue }
                let path = call.path.replacingOccurrences(of: "{id}", with: id)
                var params = Junk.mutate(Junk.valid(op.params, &g), &g) as? [String: Any] ?? [:]
                params["id"] = nil
                let r = AgentRouter.route(request(call.method, path, body: data(params)), port: 9004, host: c.host)
                expectWellFormed(r, "\(op.name)")
                if let stray = params.keys.first(where: { $0.hasPrefix("stray_") }), call.method != "GET" {
                    #expect(r.status >= 400, "\(op.name) took a stray key \(stray)")
                }
            }
        }
    }
}
