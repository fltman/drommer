import Foundation
import Network
import Testing
@testable import DrommerCore

/// A redirect from a local server isn't remembered (COMFORT 620092e): a tiny server on 127.0.0.1 (a port of its own,
/// 0) first answers /old with 301 to /new, then /old itself; the second request through LocalHTTP must reach /old.
@Suite struct LocalHTTPTests {
    final class Server: @unchecked Sendable {
        let listener: NWListener
        private let lock = NSLock()
        private var moved = true
        private(set) var port: UInt16 = 0

        init() throws {
            let p = NWParameters.tcp
            p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 0)
            listener = try NWListener(using: p)
        }

        func stopRedirecting() { lock.withLock { moved = false } }

        func start() async throws {
            let ready = AsyncStream<UInt16?> { c in
                listener.stateUpdateHandler = { [listener] s in
                    switch s {
                    case .ready: c.yield(listener.port?.rawValue); c.finish()
                    case .failed, .cancelled: c.yield(nil); c.finish()
                    default: break
                    }
                }
            }
            listener.newConnectionHandler = { [self] conn in
                conn.start(queue: .global())
                conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [self] data, _, _, _ in
                    let request = String(decoding: data ?? Data(), as: UTF8.self)
                    let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
                    let redirect = lock.withLock { moved } && path == "/old"
                    let body = Data((path == "/old" ? "old" : "new").utf8)
                    let head = redirect
                        ? "HTTP/1.1 301 Moved Permanently\r\nLocation: /new\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                        : "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
                    conn.send(content: Data(head.utf8) + (redirect ? Data() : body), completion: .contentProcessed { _ in conn.cancel() })
                }
            }
            listener.start(queue: .global())
            for await p in ready { port = try #require(p) }
        }
    }

    @Test func aRedirectFromALocalServerIsNotRemembered() async throws {
        let server = try Server()
        try await server.start()
        defer { server.listener.cancel() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/old"))
        let (first, _) = try await LocalHTTP.session.data(from: url)
        #expect(String(decoding: first, as: UTF8.self) == "new")   // the 301 was followed
        server.stopRedirecting()
        let (second, _) = try await LocalHTTP.session.data(from: url)
        #expect(String(decoding: second, as: UTF8.self) == "old")  // and not remembered
    }

    @Test func theLocalSessionKeepsNothing() {
        let c = LocalHTTP.session.configuration
        #expect(c.urlCache == nil && c.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(c.httpCookieStorage == nil || c.httpCookieStorage !== HTTPCookieStorage.shared)
    }
}
