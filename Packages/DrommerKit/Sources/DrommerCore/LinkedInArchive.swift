import Foundation
import SQLite3

/// The speaker's own LinkedIn archive (linkedinexporter's `linkedin.db`), read where it lies, read only (PLAN §2.6),
/// at a folder the person chose in Settings. Queries ported from presenter-2 `server/linkedin.ts`.
///
/// Only the speaker's own posts (`is_own = 1`, not reposts) and own articles are ever read: other people's comments,
/// names and profiles in the archive are never queried, so they can't reach an AI service or a slide (the
/// coordinator's rule, 2026-11-25).
public struct LinkedInArchive: Sendable {
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    public var database: URL { folder.appending(path: "linkedin.db") }
    public var mediaFolder: URL { folder.appending(path: "media") }
    public var available: Bool { FileManager.default.fileExists(atPath: database.path) }

    public struct Hit: Sendable, Equatable, Identifiable {
        public enum Kind: String, Sendable { case post, article }
        public var id: String
        public var kind: Kind
        public var title: String
        public var date: String
        public var url: String
        public var snippet: String

        public init(id: String, kind: Kind, title: String, date: String, url: String, snippet: String) {
            self.id = id
            self.kind = kind
            self.title = title
            self.date = date
            self.url = url
            self.snippet = snippet
        }
    }

    public struct Post: Sendable, Equatable {
        public var id: String
        public var title: String
        public var body: String
        public var url: String
        public var date: String
        /// The post's stored media, inside the archive's media folder only.
        public var media: [URL]
    }

    public struct ArchiveError: Error, Equatable, CustomStringConvertible {
        public var message: String
        public var description: String { message }
    }

    // MARK: Reading

    func withDB<T>(_ body: (OpaquePointer) throws(ArchiveError) -> T) throws(ArchiveError) -> T {
        guard available else { throw ArchiveError(message: "The LinkedIn archive isn't there. Choose its folder in Settings.") }
        var db: OpaquePointer?
        // Read only; immutable so SQLite never writes (no journal, no WAL) in someone's archive.
        let uri = "file:\(database.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? database.path)?mode=ro&immutable=1"
        guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else {
            throw ArchiveError(message: "The LinkedIn archive couldn't be opened.")
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 200)
        return try body(db)
    }

    func rows(_ db: OpaquePointer, _ sql: String, _ binds: [String]) throws(ArchiveError) -> [[String]] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw ArchiveError(message: "The LinkedIn archive couldn't be read (\(String(cString: sqlite3_errmsg(db)))).")
        }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, b) in binds.enumerated() { sqlite3_bind_text(stmt, Int32(i + 1), b, -1, transient) }
        var out: [[String]] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            out.append((0..<sqlite3_column_count(stmt)).map { c in sqlite3_column_text(stmt, c).map { String(cString: $0) } ?? "" })
        }
        return out
    }

    static func ftsQuery(_ q: String) -> String {
        let tokens = q.split { !$0.isLetter && !$0.isNumber && $0 != "_" }.prefix(12).map { "\"\($0)\"" }
        return tokens.joined(separator: " AND ")
    }

    static func title(_ text: String) -> String { String(text.split(separator: "\n").first.map(String.init)?.prefix(120) ?? "") }

    /// The speaker's own posts and articles matching the words (all words), newest first; empty words: the latest posts.
    public func search(_ query: String) throws(ArchiveError) -> [Hit] {
        let match = Self.ftsQuery(query)
        return try withDB { db throws(ArchiveError) in
            let posts = match.isEmpty
                ? try rows(db, "SELECT p.urn, p.text, p.posted_at, p.permalink FROM posts p WHERE p.is_own = 1 AND p.is_repost = 0 ORDER BY p.posted_at DESC LIMIT 16", [])
                : try rows(db, "SELECT p.urn, p.text, p.posted_at, p.permalink FROM posts_fts f JOIN posts p ON p.urn = f.urn WHERE posts_fts MATCH ? AND p.is_own = 1 AND p.is_repost = 0 ORDER BY p.posted_at DESC LIMIT 16", [match])
            let articles = match.isEmpty ? [] : try rows(db, "SELECT a.url, a.title, a.published_at, a.body FROM articles_fts f JOIN articles a ON a.url = f.url WHERE articles_fts MATCH ? ORDER BY a.published_at DESC LIMIT 5", [match])
            return posts.map { Hit(id: $0[0], kind: .post, title: Self.title($0[1]), date: String($0[2].prefix(10)), url: $0[3], snippet: String($0[1].prefix(350))) }
                + articles.map { Hit(id: $0[0], kind: .article, title: $0[1], date: String($0[2].prefix(10)), url: $0[0], snippet: String($0[3].prefix(350))) }
        }
    }

    /// One own post or article, with its stored media. A post that isn't the speaker's own is "not found".
    public func post(_ id: String) throws(ArchiveError) -> Post {
        try withDB { db throws(ArchiveError) in
            if id.hasPrefix("http") {
                guard let a = try rows(db, "SELECT title, body, published_at FROM articles WHERE url = ?", [id]).first else {
                    throw ArchiveError(message: "That article isn't in the archive.")
                }
                return Post(id: id, title: a[0], body: a[1], url: id, date: String(a[2].prefix(10)), media: [])
            }
            guard let p = try rows(db, "SELECT urn, text, permalink, posted_at FROM posts WHERE urn = COALESCE((SELECT urn FROM post_aliases WHERE alias_urn = ?), ?) AND is_own = 1 AND is_repost = 0", [id, id]).first else {
                throw ArchiveError(message: "That post isn't among the speaker's own posts in the archive.")
            }
            let media = try rows(db, "SELECT m.local_path FROM post_media pm JOIN media m ON m.id = pm.media_id WHERE pm.urn = ? AND m.status = 'stored' AND m.local_path IS NOT NULL ORDER BY pm.position", [p[0]])
            let root = mediaFolder.standardizedFileURL.resolvingSymlinksInPath().path + "/"
            let files = media.compactMap { row -> URL? in
                let u = mediaFolder.appending(path: row[0]).standardizedFileURL.resolvingSymlinksInPath()
                return u.path.hasPrefix(root) && FileManager.default.fileExists(atPath: u.path) ? u : nil
            }
            return Post(id: p[0], title: Self.title(p[1]), body: p[1], url: p[2], date: String(p[3].prefix(10)), media: files)
        }
    }
}
