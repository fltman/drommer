import CryptoKit
import DrommerCore
import DrommerSession
import Foundation

/// presenter-2's phone relay protocol (`shared/relay.ts`, `server/phone-relay.ts`, `server/relay-server.ts`), host side,
/// byte for byte, so the relay and phone page already deployed work with Drömmer (PLAN §2.7).
///
/// The host connects out to `<relay>/relay/host` (Authorization: Bearer <host secret>), says `{room, token}`, and then
/// exchanges `{type, packet}` frames. Every packet is AES-GCM with a key that exists only on this Mac and in the QR
/// link's fragment; the relay forwards packets it can't read.
public enum RelayProtocol {
    /// 32 random bytes as hex (presenter-2 `relaySecret`): rooms, tokens and keys alike.
    public static func secret() -> String {
        var b = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, b.count, &b) != errSecSuccess {
            // Never all zeros: the system's generator is cryptographic on Apple's systems too.
            var g = SystemRandomNumberGenerator()
            b = (0..<32).map { _ in UInt8.random(in: 0...255, using: &g) }
        }
        return b.map { String(format: "%02x", $0) }.joined()
    }

    public enum Direction: String, Sendable { case host, phone }

    public struct Packet: Codable, Equatable, Sendable {
        public var iv: String
        public var data: String
        public init(iv: String, data: String) {
            self.iv = iv
            self.data = data
        }
    }

    public struct CryptoError: Error, Equatable {}

    static func bytes(_ hex: String) -> Data? {
        guard hex.count % 2 == 0, hex.allSatisfy(\.isHexDigit) else { return nil }
        var d = Data(capacity: hex.count / 2)
        var i = hex.startIndex
        while i < hex.endIndex {
            let j = hex.index(i, offsetBy: 2)
            guard let b = UInt8(hex[i..<j], radix: 16) else { return nil }
            d.append(b)
            i = j
        }
        return d
    }

    static func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

    static func key(_ secret: String) throws(CryptoError) -> SymmetricKey {
        guard secret.count == 64, let b = bytes(secret.lowercased()) else { throw CryptoError() }
        return SymmetricKey(data: b)
    }

    static func aad(_ room: String, _ direction: Direction) -> Data { Data("presenter2:\(room):\(direction.rawValue)".utf8) }

    /// WebCrypto's AES-GCM output is ciphertext followed by the 16-byte tag; so is this.
    public static func encrypt(_ plaintext: Data, secret: String, room: String, direction: Direction) throws(CryptoError) -> Packet {
        let k = try key(secret)
        guard let sealed = try? AES.GCM.seal(plaintext, using: k, nonce: AES.GCM.Nonce(), authenticating: aad(room, direction)) else { throw CryptoError() }
        return Packet(iv: hex(Data(sealed.nonce)), data: hex(sealed.ciphertext + sealed.tag))
    }

    public static func decrypt(_ p: Packet, secret: String, room: String, direction: Direction) throws(CryptoError) -> Data {
        let k = try key(secret)
        guard p.iv.count == 24, p.data.count <= 240_000, let iv = bytes(p.iv.lowercased()), let all = bytes(p.data.lowercased()), all.count >= 16,
              let nonce = try? AES.GCM.Nonce(data: iv),
              let box = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: all.prefix(all.count - 16), tag: all.suffix(16)),
              let plain = try? AES.GCM.open(box, using: k, authenticating: aad(room, direction)) else { throw CryptoError() }
        return plain
    }

    /// The commands a phone may send (presenter-2 `remoteCommands`).
    public static let remoteCommands: Set<String> = ["next", "prev", "hold", "timer", "confirm", "dismiss", "blackout",
                                                     "poll-open", "poll-close", "poll-reveal", "poll-hide", "glitch", "glitch-stop"]

    public struct Command: Equatable, Sendable {
        public var id: String
        public var epoch: Int
        public var command: String
        /// The phone page's own random id and its count, which only goes up (the replay guard). Empty and 0 from a
        /// page that doesn't send them (presenter-2's own phone page, on its relay).
        public var phone: String = ""
        public var seq: Int = 0
    }

    /// A relay that keeps a phone's packet could send it again: each phone page's count must go up, and a count it has
    /// already used is refused (poll commands too). Remembers the last 64 phone pages, more than a talk sees. A page
    /// without a count (presenter-2's) is held to its command ids instead: the last 64 are refused a second time.
    public struct ReplayGuard: Sendable {
        private var last: [String: Int] = [:]
        private var order: [String] = []
        private var ids: [String] = []
        public init() {}

        public mutating func accept(_ c: Command) -> Bool {
            if c.phone.isEmpty {
                guard !ids.contains(c.id) else { return false }
                ids.append(c.id)
                if ids.count > 64 { ids.removeFirst() }
                return true
            }
            if let seen = last[c.phone] {
                guard c.seq > seen else { return false }
            } else {
                order.append(c.phone)
                if order.count > 64 { last[order.removeFirst()] = nil }
            }
            last[c.phone] = c.seq
            return true
        }
    }

    /// A decrypted phone message, checked as presenter-2 checks it; anything else is ignored, never executed.
    public static func command(from plaintext: Data) -> Command? {
        guard let o = (try? JSONSerialization.jsonObject(with: plaintext)) as? [String: Any], o["type"] as? String == "command",
              let id = o["id"] as? String, id.range(of: "^[a-zA-Z0-9-]{16,100}$", options: .regularExpression) != nil,
              let epoch = (o["epoch"] as? NSNumber).flatMap({ CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0 }), epoch.doubleValue == epoch.doubleValue.rounded(),
              let command = o["command"] as? String, remoteCommands.contains(command) else { return nil }
        guard o["phone"] != nil || o["seq"] != nil else { return Command(id: id, epoch: epoch.intValue, command: command) }
        // Both or neither, and well-formed when sent.
        guard let phone = o["phone"] as? String, phone.range(of: "^[a-f0-9]{16,64}$", options: .regularExpression) != nil,
              let seq = (o["seq"] as? NSNumber).flatMap({ CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0 }),
              seq.doubleValue == seq.doubleValue.rounded(), seq.doubleValue >= 1, seq.doubleValue < 1e12 else { return nil }
        return Command(id: id, epoch: epoch.intValue, command: command, phone: phone, seq: seq.intValue)
    }

    /// The phone link: the relay's own page, with room, token and key in the fragment (never sent to the relay).
    public static func phoneLink(origin: String, room: String, token: String, key: String) -> String {
        "\(origin)/remote#room=\(room)&token=\(token)&key=\(key)"
    }

    public static let httpsPrefix = "https://"

    /// A relay address: HTTPS without path, query or credentials (or http on localhost for tests) — presenter-2 `relayOrigin`.
    public static func origin(_ s: String) -> String? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)), let scheme = u.scheme?.lowercased(), let host = u.host,
              u.user == nil, u.password == nil, u.query == nil, u.fragment == nil, u.path.isEmpty || u.path == "/" else { return nil }
        let local = ["localhost", "127.0.0.1", "::1"].contains(host)
        guard scheme == "https" || (scheme == "http" && local) else { return nil }
        return "\(scheme)://\(host)\(u.port.map { ":\($0)" } ?? "")"
    }
}

/// What the phone shows (presenter-2 `RemoteSnapshot`): the current step's title and private notes, what's next, the
/// timer, support, a suggestion. The JSON keys are presenter-2's, so its phone page reads it unchanged.
public struct RemoteSnapshot: Encodable, Sendable {
    public struct Current: Encodable, Sendable {
        var title: String
        var accent: String
        var notes: [String]
        var question: String
        var contentSummary: String
        var contentPoints: [String]
    }
    public struct SuggestionView: Encodable, Sendable {
        var target: Int
        var reason: String
        var epoch: Int
        var utteranceId: String
    }

    var id: String
    var version: Int
    var epoch: Int
    var step: Int
    var held: Bool
    var blackout: Bool
    var runningSince: Double?
    var elapsed: Double
    var coach: String
    var question: String
    var answer: String
    var insight: String
    var suggestion: SuggestionView?
    var videoWaiting: Bool
    var detour: Bool
    var title: String
    var count: Int
    var current: Current
    var next: String
    var glitchStartedAt: Double?

    /// From the live session. Times in milliseconds since 1970, as presenter-2 sends them.
    public init(_ s: Session) {
        let st = s.state
        id = st.id.uuidString
        version = st.version
        epoch = st.epoch
        step = st.step
        held = st.held
        blackout = st.blackout
        runningSince = st.runningSince.map { $0.timeIntervalSince1970 * 1000 }
        elapsed = st.elapsed * 1000
        coach = st.coach
        question = st.question
        answer = st.answer
        insight = st.insight
        suggestion = st.suggestion.map { SuggestionView(target: $0.target, reason: $0.reason, epoch: $0.epoch, utteranceId: $0.utterance) }
        videoWaiting = s.videoWaiting
        detour = st.detour != nil
        glitchStartedAt = st.glitchStartedAt.map { $0.timeIntervalSince1970 * 1000 }
        title = s.talk.settings.title
        count = s.steps.count
        let c = s.currentContent ?? SlideContent()
        current = Current(title: c.title, accent: c.accent, notes: c.notes, question: c.question, contentSummary: c.summary, contentPoints: c.points)
        if st.detour != nil {
            let back = s.current.flatMap { s.talk.content(of: $0.subslide ?? $0.slide) }
            next = [back?.title ?? "", back?.accent ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        } else if s.steps.indices.contains(st.step + 1) {
            let n = s.talk.content(of: s.steps[st.step + 1].subslide ?? s.steps[st.step + 1].slide)
            next = [n?.title ?? "", n?.accent ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
        } else {
            next = ""
        }
    }

    public func message() -> Data {
        struct Envelope: Encodable { let type = "snapshot"; let value: RemoteSnapshot }
        return (try? JSONEncoder().encode(Envelope(value: self))) ?? Data()
    }
}
