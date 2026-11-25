import Foundation
import SQLite3
import Testing
@testable import DrommerCore

/// An invented archive in linkedinexporter's shape (from presenter-2's queries): the speaker's own posts, someone
/// else's post and a comment table full of other people's words that must never come out.
struct FakeArchive {
    let folder: URL

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "linkedin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appending(path: "media"), withIntermediateDirectories: true)
        try tinyPNG.write(to: folder.appending(path: "media/own.png"))
        try tinyPNG.write(to: folder.deletingLastPathComponent().appending(path: "outside-\(UUID().uuidString).png"))
        var db: OpaquePointer?
        sqlite3_open(folder.appending(path: "linkedin.db").path, &db)
        let sql = """
        CREATE TABLE posts (urn TEXT PRIMARY KEY, text TEXT, posted_at TEXT, permalink TEXT, is_own INTEGER, is_repost INTEGER, author_name TEXT);
        CREATE VIRTUAL TABLE posts_fts USING fts5(urn UNINDEXED, text);
        CREATE TABLE articles (url TEXT PRIMARY KEY, title TEXT, body TEXT, published_at TEXT);
        CREATE VIRTUAL TABLE articles_fts USING fts5(url UNINDEXED, title, body);
        CREATE TABLE post_aliases (alias_urn TEXT, urn TEXT);
        CREATE TABLE media (id INTEGER PRIMARY KEY, local_path TEXT, kind TEXT, status TEXT);
        CREATE TABLE post_media (urn TEXT, media_id INTEGER, position INTEGER);
        CREATE TABLE comments (urn TEXT, author_name TEXT, text TEXT);
        INSERT INTO posts VALUES ('own-1', 'Agenter i vardagen\nEtt invented inlägg om agenter.', '2026-10-01T10:00:00', 'https://example.com/own-1', 1, 0, 'The speaker');
        INSERT INTO posts VALUES ('other-1', 'OTHER-PERSON agenter är farliga', '2026-10-02T10:00:00', 'https://example.com/other-1', 0, 0, 'OTHER-PERSON');
        INSERT INTO posts VALUES ('repost-1', 'REPOSTED agenter', '2026-10-03T10:00:00', 'https://example.com/repost-1', 1, 1, 'The speaker');
        INSERT INTO posts_fts VALUES ('own-1', 'Agenter i vardagen Ett invented inlägg om agenter.');
        INSERT INTO posts_fts VALUES ('other-1', 'OTHER-PERSON agenter är farliga');
        INSERT INTO posts_fts VALUES ('repost-1', 'REPOSTED agenter');
        INSERT INTO articles VALUES ('https://example.com/article', 'Om agenter', 'En invented artikel om agenter.', '2026-09-01');
        INSERT INTO articles_fts VALUES ('https://example.com/article', 'Om agenter', 'En invented artikel om agenter.');
        INSERT INTO media VALUES (1, 'own.png', 'image', 'stored');
        INSERT INTO media VALUES (2, '../\(folder.deletingLastPathComponent().lastPathComponent)/escape.png', 'image', 'stored');
        INSERT INTO post_media VALUES ('own-1', 1, 0);
        INSERT INTO post_media VALUES ('own-1', 2, 1);
        INSERT INTO comments VALUES ('own-1', 'COMMENTER', 'COMMENT-TEXT agenter');
        """
        sqlite3_exec(db, sql, nil, nil, nil)
        sqlite3_close(db)
    }
}

@Suite struct LinkedInTests {
    @Test func onlyTheSpeakersOwnWordsComeOut() throws {
        let f = try FakeArchive()
        defer { try? FileManager.default.removeItem(at: f.folder) }
        let archive = LinkedInArchive(folder: f.folder)
        let hits = try archive.search("agenter")
        #expect(hits.map(\.id).sorted() == ["https://example.com/article", "own-1"])
        let all = hits.map { $0.title + $0.snippet }.joined()
        for foreign in ["OTHER-PERSON", "REPOSTED", "COMMENT", "COMMENTER"] { #expect(!all.contains(foreign), "\(foreign) came out") }
        #expect(try archive.search("").map(\.id) == ["own-1"])
        #expect(throws: LinkedInArchive.ArchiveError.self) { try archive.post("other-1") }
    }

    @Test func aPostBringsOnlyMediaInsideTheArchive() throws {
        let f = try FakeArchive()
        defer { try? FileManager.default.removeItem(at: f.folder) }
        let p = try LinkedInArchive(folder: f.folder).post("own-1")
        #expect(p.title == "Agenter i vardagen" && p.url == "https://example.com/own-1")
        #expect(p.media.map(\.lastPathComponent) == ["own.png"], "a path leading out of the media folder is refused")
    }

    @Test func theArchiveIsNeverWritten() throws {
        let f = try FakeArchive()
        defer { try? FileManager.default.removeItem(at: f.folder) }
        let before = try FileManager.default.attributesOfItem(atPath: f.folder.appending(path: "linkedin.db").path)[.modificationDate] as? Date
        _ = try LinkedInArchive(folder: f.folder).search("agenter")
        let after = try FileManager.default.attributesOfItem(atPath: f.folder.appending(path: "linkedin.db").path)[.modificationDate] as? Date
        #expect(before == after)
        let files = try FileManager.default.contentsOfDirectory(atPath: f.folder.path).sorted()
        #expect(files == ["linkedin.db", "media"], "no journal or WAL left beside it")
        #expect(throws: LinkedInArchive.ArchiveError.self) { try LinkedInArchive(folder: f.folder.appending(path: "nope")).search("x") }
    }
}
