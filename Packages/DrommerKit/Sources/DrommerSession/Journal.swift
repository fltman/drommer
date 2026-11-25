import DrommerCore
import Foundation

/// What a crash or restart must not lose (presenter-2 IMPROVEMENTS §1): the frozen talk and the session.
public struct JournalEntry: Codable, Equatable, Sendable {
    public static let version = 1

    public var version: Int
    public var savedAt: Date
    /// The display name of the talk's document, so "Continue the Talk" can say which.
    public var documentName: String
    public var talk: Talk
    public var state: SessionState

    public init(savedAt: Date = Date(), documentName: String, talk: Talk, state: SessionState) {
        version = Self.version
        self.savedAt = savedAt
        self.documentName = documentName
        self.talk = talk
        self.state = state
    }
}

/// The session journal: one file, written atomically after every change of step, insight or result, so a crash
/// costs at most the change in flight. Removed when the presenter stops presenting.
public struct Journal: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// The journal in a folder (the app's container): `session-journal.json`.
    public init(folder: URL) { url = folder.appending(path: "session-journal.json") }

    public func write(_ entry: JournalEntry) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(entry).write(to: url, options: [.atomic])
    }

    public enum ReadResult: Equatable, Sendable {
        case none
        case entry(JournalEntry)
        /// There is a file but it can't be read (newer version, damaged). It is kept, never removed by the app.
        case unreadable(String)
    }

    public func read() -> ReadResult {
        guard let data = try? Data(contentsOf: url) else { return .none }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let entry = try? decoder.decode(JournalEntry.self, from: data) else {
            return .unreadable("The session journal at \(url.path) can't be read.")
        }
        guard entry.version <= JournalEntry.version else {
            return .unreadable("The session journal was written by a newer Drömmer (version \(entry.version)).")
        }
        return .entry(entry)
    }

    /// Where the presented talk's package is, as the app's bookmark (opaque here): written once at Present, so
    /// Continue can place again the media the background copy hadn't placed yet (PresentingMedia.resume). Beside the
    /// journal, not in it, since the journal is written at every step. Removed with it.
    public var sourceURL: URL { url.deletingLastPathComponent().appending(path: "session-source.bookmark") }

    public func writeSource(_ bookmark: Data?) throws {
        guard let bookmark else {
            if FileManager.default.fileExists(atPath: sourceURL.path) { try FileManager.default.removeItem(at: sourceURL) }
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bookmark.write(to: sourceURL, options: [.atomic])
    }

    public func readSource() -> Data? { try? Data(contentsOf: sourceURL) }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        try writeSource(nil)
    }
}
