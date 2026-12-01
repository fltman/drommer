import Foundation

/// What the relay and the audience may see of a poll (presenter-2 `PublicPoll`): never more. Counts only once revealed.
public struct PublicPoll: Codable, Equatable, Sendable {
    public var id: String
    public var question: String
    public var options: [String]
    public var language: String
    public var open: Bool
    public var revealed: Bool
    public var total: Int
    public var counts: [Int]?
}

/// One round of a poll slide (presenter-2 `PollRound`): one vote per voter (a later vote replaces the earlier), at most
/// 5000 voters, only while open. Votes stay on this Mac; the audience sees counts only after Show Result.
public struct PollRound: Sendable, Equatable {
    public let id: String
    public let question: String
    public let options: [String]
    public let language: String
    public var open = false
    public var revealed = false
    private var votes: [String: Int] = [:]

    public init?(question: String, options: [String], language: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let o = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !q.isEmpty, q.count <= 180, (2...6).contains(o.count), o.allSatisfy({ !$0.isEmpty && $0.count <= 80 }),
              Set(o.map { $0.lowercased() }).count == o.count else { return nil }
        id = UUID().uuidString.lowercased()
        self.question = q
        self.options = o
        self.language = language.hasPrefix("en") ? "en" : "sv"
    }

    public enum VoteError: Error, Equatable { case changed, closed, invalid, full }

    public mutating func vote(voter: String, pollID: String, option: Int) throws(VoteError) {
        guard pollID == id else { throw .changed }
        guard open else { throw .closed }
        guard voter.range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil, options.indices.contains(option) else { throw .invalid }
        guard votes.count < 5000 || votes[voter] != nil else { throw .full }
        votes[voter] = option
    }

    public var counts: [Int] {
        var c = Array(repeating: 0, count: options.count)
        for o in votes.values { c[o] += 1 }
        return c
    }

    public var total: Int { votes.count }

    public var snapshot: PublicPoll {
        PublicPoll(id: id, question: question, options: options, language: language, open: open, revealed: revealed,
                   total: total, counts: revealed ? counts : nil)
    }
}

/// The audience side of presenter-2's relay (`server/audience-polls.ts`): its own rooms, its own protocol, no
/// encryption because nothing private passes (only `PublicPoll` and votes). The relay gives a six-digit code; the
/// audience opens `<relay>/join?code=…`. Connects only when the presenter opens voting.
public actor AudienceHost {
    public struct Status: Sendable, Equatable {
        public var connected: Bool
        public var code: String
        public init(connected: Bool, code: String) {
            self.connected = connected
            self.code = code
        }
    }

    public enum StartError: Error, Equatable { case badOrigin, unreachable }

    let origin: String
    let hostSecret: String
    let poll: @Sendable () async -> PublicPoll?
    let vote: @Sendable (_ voter: String, _ pollID: String, _ option: Int) async -> String?
    let changed: @Sendable (Status) -> Void

    private let room = RelayProtocol.secret()
    private let token = RelayProtocol.secret()
    private var socket: URLSessionWebSocketTask?
    private var stopped = true
    private var connected = false
    private var code = ""
    private var heartbeat: Task<Void, Never>?
    private var pendingUpdate: Task<Void, Never>?
    private var generation = 0
    private let session = URLSession(configuration: .ephemeral)

    /// - vote: counts a vote; returns an error message or nil.
    public init(origin: String, hostSecret: String, poll: @escaping @Sendable () async -> PublicPoll?,
                vote: @escaping @Sendable (String, String, Int) async -> String?, changed: @escaping @Sendable (Status) -> Void) {
        self.origin = origin
        self.hostSecret = hostSecret
        self.poll = poll
        self.vote = vote
        self.changed = changed
    }

    public static func joinLink(origin: String, code: String) -> String { "\(origin)/join?code=\(code)" }

    /// Connects (once; the same room and code for the whole talk) and waits up to nine seconds. Returns the code.
    public func start() async throws(StartError) -> String {
        guard RelayProtocol.origin(origin) != nil, hostSecret.count >= 32 else { throw .badOrigin }
        if stopped {
            stopped = false
            connect()
            heartbeat?.cancel()
            heartbeat = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    await self.publish()
                }
            }
        }
        for _ in 0..<90 where !connected && !stopped { try? await Task.sleep(for: .milliseconds(100)) }
        guard connected else { stop(); throw .unreachable }
        return code
    }

    private func connect() {
        guard !stopped, let url = URL(string: origin.replacingOccurrences(of: "http", with: "ws", options: .anchored) + "/audience/host") else { return }
        generation += 1
        let mine = generation
        var r = URLRequest(url: url)
        r.timeoutInterval = 8
        r.setValue("Bearer \(hostSecret)", forHTTPHeaderField: "Authorization")
        let ws = session.webSocketTask(with: r)
        ws.maximumMessageSize = 12_000
        socket = ws
        ws.resume()
        let hello = (try? JSONSerialization.data(withJSONObject: ["room": room, "token": token])) ?? Data()
        ws.send(.string(String(decoding: hello, as: UTF8.self))) { _ in }
        receive(ws, generation: mine)
    }

    private func receive(_ ws: URLSessionWebSocketTask, generation mine: Int) {
        ws.receive { result in Task { await self.received(result, ws: ws, generation: mine) } }
    }

    private func received(_ result: Result<URLSessionWebSocketTask.Message, Error>, ws: URLSessionWebSocketTask, generation mine: Int) async {
        guard mine == generation, !stopped else { return }
        switch result {
        case .failure:
            connected = false
            report()
            if ws.closeCode.rawValue == 4001 { stopped = true; code = ""; report(); return }
            Task {
                try? await Task.sleep(for: .milliseconds(1500))
                self.reconnect()
            }
        case .success(let message):
            let text: String = switch message {
            case .string(let s): s
            case .data(let d): String(decoding: d, as: UTF8.self)
            @unknown default: ""
            }
            await handle(text, ws: ws)
            if mine == generation, !stopped { receive(ws, generation: mine) }
        }
    }

    private func reconnect() { if !stopped { connect() } }

    private func handle(_ text: String, ws: URLSessionWebSocketTask) async {
        guard let o = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any], let type = o["type"] as? String else { return }
        if type == "ready", let c = o["code"] as? String, c.range(of: "^[0-9]{6}$", options: .regularExpression) != nil {
            connected = true
            code = c
            report()
            await publish()
        } else if type == "vote", let connection = o["connection"] as? String, let id = o["id"] as? String {
            let voter = o["voter"] as? String ?? "", pollID = o["pollId"] as? String ?? ""
            let option = (o["option"] as? NSNumber).flatMap { CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0.intValue } ?? -1
            let error = await vote(voter, pollID, option)
            var ack: [String: Any] = ["type": "ack", "connection": connection, "id": id]
            if let error { ack["error"] = error }
            send(ack)
            // Results travel at most five times a second, as in presenter-2.
            if error == nil, pendingUpdate == nil {
                pendingUpdate = Task {
                    try? await Task.sleep(for: .milliseconds(200))
                    await self.flush()
                }
            }
        }
    }

    private func flush() async {
        pendingUpdate = nil
        await publish()
    }

    /// Sends the poll as it is now (or null when the slide isn't a poll).
    public func publish() async {
        guard connected, !stopped else { return }
        let p = await poll()
        let value: Any = p.flatMap { (try? JSONSerialization.jsonObject(with: JSONEncoder().encode($0))) } ?? NSNull()
        send(["type": "snapshot", "poll": value])
    }

    private func send(_ json: [String: Any]) {
        guard let ws = socket, let data = try? JSONSerialization.data(withJSONObject: json) else { return }
        ws.send(.string(String(decoding: data, as: UTF8.self))) { _ in }
    }

    public func stop() {
        guard !stopped else { return }
        stopped = true
        connected = false
        code = ""
        heartbeat?.cancel(); pendingUpdate?.cancel(); pendingUpdate = nil
        if let ws = socket {
            ws.send(.string("{\"type\":\"end\"}")) { _ in ws.cancel(with: .normalClosure, reason: nil) }
        }
        socket = nil
        report()
    }

    private func report() { changed(Status(connected: connected, code: code)) }
}

/// What the presenter hears through VoiceOver when the poll on the stage opens, closes, or shows or hides its result,
/// from the presenter's buttons, the phone or an agent (2026-12-01). Moving to another poll slide says nothing here:
/// the step itself is said.
public enum PollSpoken: Equatable, Sendable { case open, closed, shown, hidden }

extension PollRound {
    public static func spoken(from old: PollRound?, to new: PollRound?) -> [PollSpoken] {
        guard let old, let new, old.id == new.id else { return [] }
        var out: [PollSpoken] = []
        if old.open != new.open { out.append(new.open ? .open : .closed) }
        if old.revealed != new.revealed { out.append(new.revealed ? .shown : .hidden) }
        return out
    }
}
