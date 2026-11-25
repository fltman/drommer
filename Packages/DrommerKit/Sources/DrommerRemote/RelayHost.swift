import Foundation

/// The host side of presenter-2's phone relay (`server/phone-relay.ts`): connects out over WSS, pairs one room, sends
/// the latest snapshot (and again every five seconds), runs the phone's commands one at a time and acknowledges each,
/// reconnects after a short drop, and ends after six hours or when stopped. If the relay can't be reached the talk goes
/// on on this Mac; the phone's controls say they are off until it is back (presenter-2 MOBILE_RELAY.md).
public actor RelayHost {
    public struct Status: Sendable, Equatable {
        public var connected: Bool
        public var phones: Int
        public init(connected: Bool, phones: Int) {
            self.connected = connected
            self.phones = phones
        }
    }

    public enum StartError: Error, Equatable { case badOrigin, unreachable }

    let origin: String
    let hostSecret: String
    let snapshot: @Sendable () async -> Data
    let run: @Sendable (RelayProtocol.Command) async -> String?
    let changed: @Sendable (Status) -> Void

    private var room = RelayProtocol.secret()
    private var token = RelayProtocol.secret()
    private var key = RelayProtocol.secret()
    private var replay = RelayProtocol.ReplayGuard()
    private var socket: URLSessionWebSocketTask?
    private var stopped = true
    private var connected = false
    private var phones = 0
    private var heartbeat: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var generation = 0
    private let session = URLSession(configuration: .ephemeral)

    /// - snapshot: the `{type: "snapshot", value}` message as JSON (RemoteSnapshot.message()).
    /// - run: runs a phone command; returns an error message or nil.
    public init(origin: String, hostSecret: String, snapshot: @escaping @Sendable () async -> Data,
                run: @escaping @Sendable (RelayProtocol.Command) async -> String?, changed: @escaping @Sendable (Status) -> Void) {
        self.origin = origin
        self.hostSecret = hostSecret
        self.snapshot = snapshot
        self.run = run
        self.changed = changed
    }

    /// Pairs a new room (new room, token and key each time) and waits up to nine seconds for the relay. Returns the phone link.
    public func start() async throws(StartError) -> String {
        guard RelayProtocol.origin(origin) != nil, hostSecret.count >= 32 else { throw .badOrigin }
        if stopped {
            room = RelayProtocol.secret(); token = RelayProtocol.secret(); key = RelayProtocol.secret()
            stopped = false
            connect()
            expiry?.cancel()
            expiry = Task { try? await Task.sleep(for: .seconds(6 * 3600)); self.stop() }
            heartbeat?.cancel()
            heartbeat = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    await self.update()
                }
            }
        }
        for _ in 0..<90 where !connected && !stopped { try? await Task.sleep(for: .milliseconds(100)) }
        guard connected else { stop(); throw .unreachable }
        return RelayProtocol.phoneLink(origin: origin, room: room, token: token, key: key)
    }

    private func connect() {
        guard !stopped, let url = URL(string: origin.replacingOccurrences(of: "http", with: "ws", options: .anchored) + "/relay/host") else { return }
        generation += 1
        let mine = generation
        var r = URLRequest(url: url)
        r.timeoutInterval = 8
        r.setValue("Bearer \(hostSecret)", forHTTPHeaderField: "Authorization")
        let ws = session.webSocketTask(with: r)
        ws.maximumMessageSize = 260_000
        socket = ws
        ws.resume()
        let hello = try? JSONSerialization.data(withJSONObject: ["room": room, "token": token])
        ws.send(.string(String(decoding: hello ?? Data(), as: UTF8.self))) { _ in }
        receive(ws, generation: mine)
    }

    private func receive(_ ws: URLSessionWebSocketTask, generation mine: Int) {
        ws.receive { result in
            Task { await self.received(result, ws: ws, generation: mine) }
        }
    }

    private func received(_ result: Result<URLSessionWebSocketTask.Message, Error>, ws: URLSessionWebSocketTask, generation mine: Int) async {
        guard mine == generation, !stopped else { return }
        switch result {
        case .failure:
            closed(code: ws.closeCode.rawValue)
        case .success(let message):
            let text: String = switch message {
            case .string(let s): s
            case .data(let d): String(decoding: d, as: UTF8.self)
            @unknown default: ""
            }
            await handle(text)
            if mine == generation, !stopped { receive(ws, generation: mine) }
        }
    }

    private func handle(_ text: String) async {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any], let type = o["type"] as? String else { return }
        switch type {
        case "ready":
            connected = true
            report()
            await update()
        case "peers":
            phones = max(0, min(4, (o["count"] as? Int) ?? 0))
            report()
        case "command":
            guard let p = o["packet"] as? [String: Any], let iv = p["iv"] as? String, let data = p["data"] as? String,
                  let plain = try? RelayProtocol.decrypt(.init(iv: iv, data: data), secret: key, room: room, direction: .phone),
                  let command = RelayProtocol.command(from: plain) else { return }   // Authentication failure: ignored, never run.
            guard replay.accept(command) else { return }   // a packet played again: ignored, no answer
            // Serial: the actor runs one command at a time; the session's ids stop a retried command moving twice.
            let error = await run(command)
            var ack: [String: Any] = ["type": "ack", "id": command.id]
            if let error { ack["error"] = error }
            await send(type: "ack", json: ack)
            await update()
        default:
            break
        }
    }

    private func closed(code: Int) {
        connected = false
        phones = 0
        report()
        if code == 4001 { stopped = true; return }
        guard !stopped else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(1500))
            self.reconnect()
        }
    }

    private func reconnect() { if !stopped { connect() } }

    /// Sends the latest snapshot now (the session changed).
    public func update() async {
        guard connected, !stopped else { return }
        let message = await snapshot()
        guard let obj = try? JSONSerialization.jsonObject(with: message) else { return }
        await send(type: "snapshot", json: obj)
    }

    private func send(type: String, json: Any) async {
        guard let ws = socket, let plain = try? JSONSerialization.data(withJSONObject: json),
              let packet = try? RelayProtocol.encrypt(plain, secret: key, room: room, direction: .host) else { return }
        let frame: [String: Any] = ["type": type, "packet": ["iv": packet.iv, "data": packet.data]]
        guard let data = try? JSONSerialization.data(withJSONObject: frame) else { return }
        try? await ws.send(.string(String(decoding: data, as: UTF8.self)))
    }

    /// Ends the room: the phones are told to scan a new code; old links stop working.
    public func stop() {
        guard !stopped else { return }
        stopped = true
        connected = false
        phones = 0
        heartbeat?.cancel(); expiry?.cancel()
        if let ws = socket {
            ws.send(.string("{\"type\":\"end\"}")) { _ in ws.cancel(with: .normalClosure, reason: nil) }
        }
        socket = nil
        report()
    }

    private func report() { changed(Status(connected: connected, phones: phones)) }
}
