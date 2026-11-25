import Foundation
import Testing
@testable import DrommerCore

/// A real (tiny) PNG: 1×1, generated, no one's picture.
let tinyPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!

@Suite struct PackageTests {
    @Test func roundTripsThroughAFileWrapper() throws {
        var (t, a, _, _, _) = sampleTalk()
        let asset = try TalkPackage.asset(for: tinyPNG, name: "dot.png")
        t = try t.applying([.addAsset(asset), .updateSlide(id: a, patch: patch { $0.media = .some(.image(asset: asset.id)); $0.notes = ["Private note"] })])
        let wrapper = try TalkPackage.wrapper(for: t, media: [asset.file: FileWrapper(regularFileWithContents: tinyPNG)])
        // Through the disk, as a document would.
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-test-\(UUID().uuidString).drommer")
        defer { try? FileManager.default.removeItem(at: url) }
        try wrapper.write(to: url, options: .atomic, originalContentsURL: nil)
        let (back, media) = try TalkPackage.read(FileWrapper(url: url))
        #expect(back == t)
        #expect(media[asset.file]?.regularFileContents == tinyPNG)
    }

    @Test func dropsMediaNoAssetNames() throws {
        let (t, _, _, _, _) = sampleTalk()
        let wrapper = try TalkPackage.wrapper(for: t, media: ["orphan.png": FileWrapper(regularFileWithContents: tinyPNG)])
        #expect(wrapper.fileWrappers?[TalkPackage.mediaFolder]?.fileWrappers?.isEmpty == true)
    }

    @Test func refusesANewerFormatInWords() throws {
        let data = Data(#"{"format": "drommer", "version": 99, "talk": {}}"#.utf8)
        #expect(throws: TalkPackage.ReadError(message: "This talk was saved by a newer Drömmer (format 99); this one reads up to 1.")) {
            try TalkPackage.talk(fromManifest: data)
        }
        #expect(throws: TalkPackage.ReadError.self) { try TalkPackage.talk(fromManifest: Data(#"{"format": "keynote", "version": 1}"#.utf8)) }
    }

    @Test func missingMediaIsSaid() throws {
        var (t, _, _, _, _) = sampleTalk()
        t.assets = [MediaAsset(id: "m-x", kind: .image, name: "x", file: "x.png", bytes: 1, sha256: "x")]
        let wrapper = try TalkPackage.wrapper(for: t, media: [:])
        #expect(throws: TalkPackage.ReadError(message: "The talk's media file x.png is missing from the package.")) { try TalkPackage.read(wrapper) }
    }

    @Test func readsAnOlderFileWithFewerFields() throws {
        let id = UUID(), s = UUID()
        let data = Data("""
        {"format": "drommer", "version": 1, "talk": {"id": "\(id)", "slides": [{"id": "\(s)", "content": {"title": "Only a title"}}]}}
        """.utf8)
        let t = try TalkPackage.talk(fromManifest: data)
        #expect(t.slides.first?.content.title == "Only a title")
        #expect(t.slides.first?.content.enabled == true)
        #expect(t.settings.duration == 20)
        #expect(t.appearance.background.style == .mist)
    }

    @Test func assetsAreReadFromTheBytes() throws {
        let a = try TalkPackage.asset(for: tinyPNG, name: "  ")
        #expect(a.kind == .image && a.file.hasSuffix(".png") && a.name == "image.png")
        #expect(try TalkPackage.asset(for: tinyPNG, name: "other.png").id == a.id)
        #expect(throws: EditError.self) { try TalkPackage.asset(for: Data("not an image".utf8), name: "fake.png") }
        let mp4 = Data([0, 0, 0, 0x18] + Array("ftypisom".utf8) + [0, 0, 0, 0])
        #expect(MediaAsset.sniff(mp4)?.kind == .video)
        #expect(MediaAsset.sniff(Data([0xFF, 0xD8, 0xFF, 0xE0]))?.ext == "jpg")
    }

    @Test func mediaKeepsItsKindInJSON() throws {
        for m: Media in [.image(asset: "m-1"), .video(asset: "m-2", autoplay: false, startLabel: "Play"), .web(url: "https://example.com"),
                         .link(url: "https://example.com"), .terminal(prompt: "Hello", showThinking: false, autoAdvance: true),
                         .poll(question: "Which?", options: ["One", "Two"])] {
            let back = try JSONDecoder().decode(Media.self, from: JSONEncoder().encode(m))
            #expect(back == m)
        }
    }
}
