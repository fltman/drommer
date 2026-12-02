import Foundation
import Testing
@testable import DrommerCore

/// An invented presenter-2 folder in presenter-2's own format (from its code), never Anders's data.
struct FakePresenter2 {
    let root: URL
    let pngHash = String(repeating: "a", count: 64)
    let editorHash = String(repeating: "b", count: 64)
    let missingHash = String(repeating: "c", count: 64)
    let outsideHash = String(repeating: "d", count: 64)

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "p2-fixture-\(UUID().uuidString)")
        let local = root.appending(path: ".local")
        try FileManager.default.createDirectory(at: local.appending(path: "legacy/slides/Intro"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: local.appending(path: "editor-media"), withIntermediateDirectories: true)
        try tinyPNG.write(to: local.appending(path: "legacy/slides/Intro/picture.png"))
        try tinyPNG.write(to: local.appending(path: "editor-media/\(editorHash).png"))
        try Data("not an image".utf8).write(to: root.appending(path: "secret.txt"))
        let steps: [[String: Any]] = [
            ["id": "deck-0", "title": "Hello", "accent": "there", "notes": ["Say hi."], "showTitle": true,
             "media": ["type": "image", "src": "/media/\(pngHash)", "alt": "x"], "qr": ["url": "https://example.com", "position": "top-left", "image": "data:"],
             "legacy": ["slide": "Intro", "mediaType": "image"], "translations": ["en": ["title": "Hello (en)"], "de": ["title": "Hallo"]]],
            ["id": "deck-0-sub-0", "title": "Step one", "media": ["type": "image", "src": "/media/\(pngHash)", "alt": "x"],
             "legacy": ["slide": "Intro", "subslide": 0, "mediaType": "image"], "showTitle": false],
            ["id": "deck-1", "title": "Diagram", "media": ["type": "diagram"]],
            ["id": "deck-2", "title": "Missing", "media": ["type": "video", "src": "/media/\(missingHash)", "autoplay": false]],
            ["id": "deck-3", "title": "Outside", "media": ["type": "image", "src": "/media/\(outsideHash)"]],
            ["id": "deck-4", "title": "Page", "media": ["type": "iframe", "src": "https://example.com"], "enabled": false],
        ]
        let library: [String: Any] = ["version": 1, "salt": "x", "assets": [pngHash: "slides/Intro/picture.png", missingHash: "slides/Intro/film.mp4", outsideHash: "../../secret.txt"],
                                      "decks": [["deck": ["id": "imported", "title": "Imported talk", "duration": 30, "language": "sv"], "steps": steps,
                                                 "summary": ["id": "imported"]],
                                                ["deck": ["id": "both", "title": "Old title"], "steps": [] as [Any], "summary": ["id": "both"]]]]
        let edited: [String: Any] = ["version": 2, "history": [:] as [String: Any], "presentations": [
            "both": ["deck": ["id": "both", "title": "Edited title", "language": "de"], "revision": "r",
                     "appearance": ["background": ["style": "dusk", "intensity": 60, "moving": false], "transition": "morph"],
                     "steps": [["id": "e1", "title": "Edited slide", "media": ["type": "image", "src": "/editor-media/\(editorHash)"]],
                               ["id": "e2", "title": "Child", "parentId": "e1"]]],
        ]]
        try JSONSerialization.data(withJSONObject: library).write(to: local.appending(path: "library.json"))
        try JSONSerialization.data(withJSONObject: edited).write(to: local.appending(path: "editor.json"))
        try JSONSerialization.data(withJSONObject: [editorHash: ["id": editorHash, "file": "\(editorHash).png", "name": "n.png", "src": "/editor-media/\(editorHash)", "type": "image"]])
            .write(to: local.appending(path: "editor-media/index.json"))
    }
}

@Suite struct ImportTests {
    @Test func listsTalksEditedFirst() throws {
        let f = try FakePresenter2()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let p = try Presenter2Import(root: f.root)
        #expect(p.entries.map(\.title) == ["Edited title", "Imported talk"])
        #expect(p.entries.last?.slides == 5 && p.entries.last?.subslides == 1)
    }

    /// presenter-2's intro film (`opening: true`) moves on to the first slide when it ends; the importer dropped the flag
    /// until 2026-12-02. A film without it, and the flag on a film that couldn't be brought over, stay off.
    @Test func anIntroFilmKeepsMovingOnWhenItEnds() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "p2-intro-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appending(path: ".local")
        try FileManager.default.createDirectory(at: local.appending(path: "legacy/slides/Intro"), withIntermediateDirectories: true)
        try Data([0, 0, 0, 0x18] + Array("ftypisom".utf8) + [0, 0, 0, 0]).write(to: local.appending(path: "legacy/slides/Intro/intro.mp4"))
        let film = String(repeating: "e", count: 64), gone = String(repeating: "f", count: 64)
        let steps: [[String: Any]] = [
            ["id": "s0", "title": "Intro", "media": ["type": "video", "src": "/media/\(film)", "opening": true]],
            ["id": "s1", "title": "Plain film", "media": ["type": "video", "src": "/media/\(film)"]],
            ["id": "s2", "title": "Gone", "media": ["type": "video", "src": "/media/\(gone)", "opening": true]],
        ]
        let library: [String: Any] = ["version": 1, "salt": "x", "assets": [film: "slides/Intro/intro.mp4"],
                                      "decks": [["deck": ["id": "intro", "title": "Invented intro"], "steps": steps, "summary": ["id": "intro"]]]]
        try JSONSerialization.data(withJSONObject: library).write(to: local.appending(path: "library.json"))
        let t = try Presenter2Import(root: root).convert("intro").talk
        #expect(t.slides.map(\.content.nextWhenFilmEnds) == [true, false, false])
        #expect(t.slides[0].content.media != nil && t.slides[2].content.media == nil)
    }

    @Test func convertsAnImportedTalk() throws {
        let f = try FakePresenter2()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let r = try Presenter2Import(root: f.root).convert("imported")
        let t = r.talk
        #expect(t.settings.title == "Imported talk" && t.settings.duration == 30 && t.settings.language == "sv")
        #expect(t.slides.map(\.content.title) == ["Hello", "Diagram", "Missing", "Outside", "Page"])
        #expect(t.slides[0].subslides.map(\.content.title) == ["Step one"])
        #expect(t.slides[0].content.qr == QRCode(url: "https://example.com", position: .topLeft))
        #expect(t.slides[0].content.translations.keys.sorted() == ["en"])
        #expect(t.slides[4].content.media == .web(url: "https://example.com") && !t.slides[4].content.enabled)
        // The picture used twice is one asset, its bytes copied in.
        #expect(t.assets.count == 1 && r.media.count == 1)
        #expect(t.slides[0].content.media?.assetID == t.slides[0].subslides[0].content.media?.assetID)
        #expect(r.media[t.assets[0].file] == tinyPNG)
        // What was left out is said: the diagram, the missing film, the file outside the folder, the German version.
        #expect(r.warnings.count == 4, "\(r.warnings)")
        #expect(t.slides[2].content.media == nil && t.slides[3].content.media == nil)
        // A talk made by the importer is valid: every reference is an asset.
        _ = try t.applying([])
        try t.validateReferences()
    }

    @Test func theEditedVersionWins() throws {
        let f = try FakePresenter2()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let r = try Presenter2Import(root: f.root).convert("both")
        #expect(r.talk.settings.title == "Edited title")
        #expect(r.talk.settings.language == "sv" && r.warnings.contains { $0.contains("\"de\"") })
        #expect(r.talk.appearance == Appearance(background: Background(style: .dusk, intensity: 60, moving: false), transition: .morph))
        #expect(r.talk.slides.count == 1 && r.talk.slides[0].subslides.map(\.content.title) == ["Child"])
        #expect(r.talk.slides[0].content.media?.assetID != nil)
    }

    @Test func aFolderWithoutTalksIsSaid() throws {
        let empty = FileManager.default.temporaryDirectory.appending(path: "p2-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: empty) }
        #expect(throws: Presenter2Import.ImportError.self) { try Presenter2Import(root: empty) }
    }
}
