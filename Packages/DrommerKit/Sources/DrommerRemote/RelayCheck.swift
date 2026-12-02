import Foundation

/// Settings › Relay's Test Connection (2026-12-02): is the relay there, is it Drömmer's relay, and does it take this
/// Mac's key? Two steps that open nothing: `GET /health` must answer `{"ok":true}`; then a host connection with the key
/// (`/relay/host`, `Authorization: Bearer <key>`) must be accepted, which a ping proves. No hello is sent, so no room is
/// made; the relay drops the socket within two seconds by itself, and the check closes it at once.
public enum RelayCheck {
    public enum Outcome: Equatable, Sendable {
        /// Reachable, Drömmer's relay, and the key accepted: phones, polls (and SMS, if set up) can work.
        case ready
        /// Reachable and Drömmer's relay, but no key on this Mac yet to try.
        case noKey
        case badAddress
        /// Nothing answered (the address, the server, HTTPS, or this Mac's network).
        case unreachable(String)
        /// Something answered, but not as Drömmer's relay does.
        case notARelay(status: Int)
        /// The relay is there and refused this key.
        case keyRefused
    }

    /// What `GET /health` gave: an answer (status and body), or why nothing answered.
    public enum Reply: Sendable { case answered(Int, Data), failed(String) }

    /// The real steps, over the network.
    public static func run(origin: String, secret: String?) async -> Outcome {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        return await run(origin: origin, secret: secret, health: { url in
            var r = URLRequest(url: url)
            r.timeoutInterval = 8
            do {
                let (data, response) = try await session.data(for: r)
                return .answered((response as? HTTPURLResponse)?.statusCode ?? 0, data)
            } catch {
                return .failed(error.localizedDescription)
            }
        }, handshake: { request in
            let ws = session.webSocketTask(with: request)
            ws.resume()
            let accepted = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
                ws.sendPing { error in done.resume(returning: error == nil) }
            }
            ws.cancel(with: .normalClosure, reason: nil)
            return accepted
        })
    }

    /// The decisions, with the two steps given (tests give stand-ins).
    public static func run(origin: String, secret: String?,
                           health: @Sendable (URL) async -> Reply,
                           handshake: @Sendable (URLRequest) async -> Bool) async -> Outcome {
        guard let o = RelayProtocol.origin(origin), let healthURL = URL(string: o + "/health"),
              let hostURL = URL(string: o.replacingOccurrences(of: "http", with: "ws", options: .anchored) + "/relay/host") else { return .badAddress }
        switch await health(healthURL) {
        case .failed(let why): return .unreachable(why)
        case .answered(let status, let data):
            let ok = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["ok"] as? Bool == true
            guard status == 200, ok else { return .notARelay(status: status) }
        }
        guard let secret, secret.count >= 32 else { return .noKey }
        var r = URLRequest(url: hostURL)
        r.timeoutInterval = 8
        r.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
        return await handshake(r) ? .ready : .keyRefused
    }
}
