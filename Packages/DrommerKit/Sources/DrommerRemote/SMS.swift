import Foundation

/// Audience SMS (presenter-2 `AudienceSms`, AUDIENCE_SMS.md): the person's own HTTP bridge (46elks → a script that
/// hands out one waiting message per GET) is polled while SMS is on and the talk is running; each message gets a short
/// AI answer (a text request) and is shown on the stage for as long as it takes to read. A message is saved before it
/// is answered, so a crash or a full disk never loses or repeats one.
public enum SMSText {
    public static let answerLimit = 220

    /// Reading time plus entrance and exit, 12–60 s (presenter-2 `smsDuration`).
    public static func duration(question: String, answer: String) -> TimeInterval {
        let words = "\(question) \(answer)".split(whereSeparator: \.isWhitespace).count
        return max(12, min(60, 4 + Double(words) * 0.35))
    }

    /// At most two sentences and 220 characters, cut at a word (presenter-2 `shortSmsAnswer`).
    public static func shortAnswer(_ text: String) -> String {
        let clean = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        var sentences: [String] = []
        clean.enumerateSubstrings(in: clean.startIndex..., options: .bySentences) { s, _, _, stop in
            if let s { sentences.append(s) }
            if sentences.count == 2 { stop = true }
        }
        let two = (sentences.isEmpty ? clean : sentences.joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " "))
            .trimmingCharacters(in: .whitespaces)
        guard two.count > answerLimit else { return two }
        let prefix = String(two.prefix(answerLimit - 1))
        if let space = prefix.lastIndex(of: " "), prefix.distance(from: prefix.startIndex, to: space) > prefix.count / 2 {
            return String(prefix[..<space]).trimmingCharacters(in: .whitespaces) + "…"
        }
        return prefix.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// Swedish mobile numbers shown as +46 70 123 45 67 (presenter-2 `smsDisplayPhone`).
    public static func displayPhone(_ phone: String) -> String {
        var digits = phone.filter { !" ()-".contains($0) }
        if digits.hasPrefix("0046") { digits = "+46" + digits.dropFirst(4) }
        guard digits.range(of: "^(\\+46|0)7[0-9]{8}$", options: .regularExpression) != nil else { return phone }
        let local = Array(digits.hasPrefix("+46") ? digits.dropFirst(3) : digits.dropFirst(1))
        return "+46 \(String(local[0..<2])) \(String(local[2..<5])) \(String(local[5..<7])) \(String(local[7...]))"
    }

    /// What the bridge returned, as presenter-2 cleans it; a web page instead of a message is an error.
    public static func clean(_ body: Data) throws(SMSError) -> String {
        guard body.count <= 16_000 else { throw .tooLarge }
        let text = String(decoding: body, as: UTF8.self)
        if text.range(of: "^\\s*(<!doctype|<html)", options: [.regularExpression, .caseInsensitive]) != nil { throw .webPage }
        let kept = text.unicodeScalars.filter { s in !(s.value < 0x20 && ![0x09, 0x0A, 0x0D].contains(s.value)) && s.value != 0x7F }
        return String(String.UnicodeScalarView(kept)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

public enum SMSError: Error, Equatable, Sendable {
    case badAddress, unreachable, http(Int), tooLarge, webPage
}

/// One audience message on its way: saved when received, again when answered, again when shown.
public struct SMSRecord: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable { case pending, ready, shown }
    public var id: String
    public var talk: String
    public var receivedAt: Date
    public var question: String
    public var answer: String
    public var status: Status
}

/// The card on the stage: question, answer, and when it started (shifted while paused).
public struct SMSCard: Equatable, Sendable {
    public var id: String
    public var question: String
    public var answer: String
    public var startedAt: Date
    public var duration: TimeInterval
}

/// Saved messages, as an atomic JSON file only this user can read (presenter-2 `SmsStore`).
public final class SMSStore: @unchecked Sendable {
    let url: URL?
    private let lock = NSLock()
    private var records: [SMSRecord] = []

    /// nil: in memory only (tests).
    public init(url: URL?) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url), let r = try? JSONDecoder().decode([SMSRecord].self, from: data) { records = r }
    }

    public func pending(talk: String) -> SMSRecord? { lock.withLock { records.first { $0.talk == talk && $0.status != .shown } } }

    public func put(_ r: SMSRecord) throws {
        try lock.withLock {
            var next = records.filter { $0.id != r.id }
            next.append(r)
            next.sort { $0.receivedAt < $1.receivedAt }
            if let url {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(next).write(to: url, options: [.atomic, .completeFileProtection])
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
            records = next
        }
    }

    public var all: [SMSRecord] { lock.withLock { records } }
}

/// The SMS desk: on/off, paused while the talk is held, blacked out or not running, one message at a time.
public actor AudienceSMS {
    public enum Status: String, Sendable { case off, waiting, answering, showing, paused, error }

    public struct View: Equatable, Sendable {
        public var enabled: Bool
        public var status: Status
        public var card: SMSCard?
        public var pausedAt: Date?
        public var error: SMSIssue?
        public static let off = View(enabled: false, status: .off, card: nil, pausedAt: nil, error: nil)
    }

    /// Errors the presenter may see, named; the words are the app's.
    public enum SMSIssue: Equatable, Sendable { case bridge(SMSError), noAnswer, notSaved }

    let receive: @Sendable () async throws(SMSError) -> String
    let answer: @Sendable (String) async -> String?
    let store: SMSStore
    let now: @Sendable () -> Date
    let changed: @Sendable (View) -> Void

    private var talk = ""
    private var enabled = false
    private var running = false
    private var busy = false
    private var card: SMSCard?
    private var record: SMSRecord?
    private var unsaved: SMSRecord?
    private var pausedAt: Date?
    private var error: SMSIssue?
    private var nextPoll = Date.distantPast
    private var generation = 0
    private var timer: Task<Void, Never>?

    /// - receive: one waiting message from the bridge, or "" when there is none.
    /// - answer: the AI's short answer, or nil (no key, no notice yet, failed): the message is shown anyway.
    public init(store: SMSStore, receive: @escaping @Sendable () async throws(SMSError) -> String, answer: @escaping @Sendable (String) async -> String?,
                now: @escaping @Sendable () -> Date = { Date() }, changed: @escaping @Sendable (View) -> Void) {
        self.store = store
        self.receive = receive
        self.answer = answer
        self.now = now
        self.changed = changed
    }

    public var view: View {
        View(enabled: enabled, status: status, card: card, pausedAt: pausedAt, error: error)
    }

    private var status: Status {
        if !enabled { return .off }
        if pausedAt != nil { return .paused }
        if busy { return .answering }
        if card != nil { return .showing }
        return error != nil ? .error : .waiting
    }

    /// The live talk as it is: which talk, and whether the audience can see the stage (running, not held, not black).
    public func sync(talk: String, running: Bool) {
        if talk != self.talk {
            generation += 1
            card = nil; record = nil; error = nil; pausedAt = nil; nextPoll = .distantPast
            if !self.talk.isEmpty { enabled = false }
            self.talk = talk
        }
        self.running = running
        let paused = !running || !enabled
        if paused, pausedAt == nil { pausedAt = now() }
        if !paused, let p = pausedAt {
            card?.startedAt += now().timeIntervalSince(p)
            pausedAt = nil
        }
        changed(view)
    }

    public func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        generation += 1
        nextPoll = .distantPast
        sync(talk: talk, running: running)
    }

    public func start() {
        guard timer == nil else { return }
        timer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                await self.tick()
            }
        }
    }

    public func stop() {
        timer?.cancel(); timer = nil
        setEnabled(false)
    }

    /// Takes the card down now (the presenter's Skip); it counts as shown.
    public func skip() {
        guard var r = record else { return }
        r.status = .shown
        do { try store.put(r); record = nil; card = nil } catch { self.error = .notSaved }
        changed(view)
    }

    public func tick() async {
        if busy { return }
        if let u = unsaved {
            do { try store.put(u); unsaved = nil } catch { self.error = .notSaved }
            changed(view)
            return
        }
        guard enabled, pausedAt == nil else { return }
        if let c = card {
            if now() >= c.startedAt.addingTimeInterval(c.duration) { skip() }
            return
        }
        guard now() >= nextPoll else { return }
        let mine = generation
        busy = true
        error = nil
        changed(view)
        defer {
            busy = false
            nextPoll = now().addingTimeInterval(error == nil ? 2 : 5)
            changed(view)
        }
        var r: SMSRecord
        if let p = store.pending(talk: talk) {
            r = p
        } else {
            let question: String
            do throws(SMSError) { question = try await receive().trimmingCharacters(in: .whitespacesAndNewlines) } catch { if mine == generation { self.error = .bridge(error) }; return }
            guard !question.isEmpty, mine == generation else { return }
            r = SMSRecord(id: UUID().uuidString.lowercased(), talk: talk, receivedAt: now(), question: String(question.prefix(1000)), answer: "", status: .pending)
            do { try store.put(r) } catch { unsaved = r; self.error = SMSIssue.notSaved; return }
        }
        guard mine == generation, enabled else { return }
        if r.status == .pending {
            let a = await answer(r.question).map(SMSText.shortAnswer) ?? ""
            guard mine == generation, enabled else { return }
            if a.isEmpty { error = .noAnswer }
            r.answer = a
            r.status = .ready
            do { try store.put(r) } catch { unsaved = r; self.error = SMSIssue.notSaved; return }
        }
        record = r
        let shown = SMSText.shortAnswer(r.answer)
        card = SMSCard(id: r.id, question: r.question, answer: shown, startedAt: now(), duration: SMSText.duration(question: r.question, answer: shown))
        if pausedAt != nil { pausedAt = now() }
    }
}

/// The bridge: one GET, no redirects, no cache, 15 s, at most 16 kB (presenter-2 `receiveSms`).
public enum SMSBridge {
    public static func validURL(_ s: String) -> URL? {
        guard let u = URL(string: s.trimmingCharacters(in: .whitespacesAndNewlines)), let scheme = u.scheme?.lowercased(), u.host != nil,
              scheme == "https" || scheme == "http" else { return nil }
        return u
    }

    public static func receive(_ url: URL, session: URLSession) async throws(SMSError) -> String {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        r.httpMethod = "GET"
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: r, delegate: NoRedirects()) } catch { throw .unreachable }
        guard let http = response as? HTTPURLResponse else { throw .unreachable }
        guard (200..<300).contains(http.statusCode) else { throw .http(http.statusCode) }
        return try SMSText.clean(data)
    }

    final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest) async -> URLRequest? { nil }
    }
}
