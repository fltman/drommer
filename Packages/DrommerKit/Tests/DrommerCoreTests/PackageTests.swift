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

    /// A save over the package the talk was read from keeps its media files as they are (linked, not read and
    /// written again), three saves in a row, with a new picture in the second; and the same wrappers still write a
    /// whole copy somewhere else (Save As, Duplicate).
    @Test func savesOverItselfWithoutRewritingMedia() throws {
        var (t, a, _, _, _) = sampleTalk()
        let first = try TalkPackage.asset(for: tinyPNG, name: "dot.png")
        t = try t.applying([.addAsset(first), .updateSlide(id: a, patch: patch { $0.media = .some(.image(asset: first.id)) })])
        let dir = FileManager.default.temporaryDirectory.appending(path: "drommer-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appending(path: "Talk.drommer")
        try TalkPackage.wrapper(for: t, media: [first.file: FileWrapper(regularFileWithContents: tinyPNG)])
            .write(to: url, options: .atomic, originalContentsURL: nil)
        func inode(_ file: String) throws -> Int {
            try FileManager.default.attributesOfItem(atPath: url.appending(path: "media/\(file)").path)[.systemFileNumber] as! Int
        }
        let before = try inode(first.file)
        var (talk, media) = try TalkPackage.read(FileWrapper(url: url, options: []))
        let second = try TalkPackage.asset(for: tinyPNG + Data([0]), name: "dot2.png")
        for round in 1...3 {
            talk.settings.title = "Round \(round)"
            if round == 2 { talk.assets.append(second); media[second.file] = FileWrapper(regularFileWithContents: tinyPNG + Data([0])) }
            try TalkPackage.wrapper(for: talk, media: media).write(to: url, options: .atomic, originalContentsURL: url)
            #expect(try inode(first.file) == before, "round \(round): the unchanged picture was written again")
            let back = try TalkPackage.read(FileWrapper(url: url, options: .immediate))
            #expect(back.talk == talk)
            #expect(back.media[first.file]?.regularFileContents == tinyPNG)
            if round >= 2 { #expect(back.media[second.file]?.regularFileContents == tinyPNG + Data([0])) }
            (talk, media) = try TalkPackage.read(FileWrapper(url: url, options: []))
        }
        let elsewhere = dir.appending(path: "Copy.drommer")
        try TalkPackage.wrapper(for: talk, media: media).write(to: elsewhere, options: .atomic, originalContentsURL: nil)
        let copy = try TalkPackage.read(FileWrapper(url: elsewhere, options: .immediate))
        #expect(copy.talk == talk)
        #expect(copy.media[first.file]?.regularFileContents == tinyPNG)
    }

    /// A new talk's first write (every byte new) runs off the main actor, and the main actor keeps answering while
    /// it does; `ready` comes before any byte is written. The window in the app is that main actor.
    @MainActor @Test func aWriteOffTheMainActorLeavesItFree() async throws {
        var t = Talk()
        var media: [String: FileWrapper] = [:]
        for i in 0..<24 {   // 24 × 2 MB of noise, like photos (nothing compresses or dedupes it)
            var g = SystemRandomNumberGenerator()
            let data = Data((0..<2_000_000).map { _ in UInt8.random(in: 0...255, using: &g) })
            // Made by hand: TalkPackage.asset(for:) rightly refuses bytes that aren't a picture.
            let file = String(format: "%032x.jpg", i)
            let asset = MediaAsset(id: "m-noise-\(i)", kind: .image, name: "noise-\(i).jpg", file: file, bytes: Int64(data.count), sha256: file)
            t.assets.append(asset)
            media[asset.file] = TalkPackage.mediaWrapper(data, file: asset.file)
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-async-\(UUID().uuidString).drommer")
        defer { try? FileManager.default.removeItem(at: url) }
        final class Seen: @unchecked Sendable {
            let lock = NSLock()
            var readyBeforeBytes: Bool?
            var done = false
        }
        let seen = Seen()
        nonisolated(unsafe) let snapshot = media
        let talk = t
        let write = Task.detached {
            defer { seen.lock.withLock { seen.done = true } }
            try TalkPackage.write(talk, media: snapshot, to: url, originalContentsURL: nil) {
                let none = !FileManager.default.fileExists(atPath: url.path)
                seen.lock.withLock { seen.readyBeforeBytes = none }
            }
        }
        var worst = Duration.zero, last = ContinuousClock.now, ticks = 0
        while !seen.lock.withLock({ seen.done }) {
            try await Task.sleep(for: .milliseconds(5))
            let now = ContinuousClock.now
            worst = max(worst, now - last)
            last = now
            ticks += 1
        }
        try await write.value
        #expect(seen.readyBeforeBytes == true)
        #expect(worst < .milliseconds(100), "the main actor waited \(worst) during the write")
        let back = try TalkPackage.read(FileWrapper(url: url, options: .immediate))
        #expect(back.talk == talk && back.media.count == 24)
        // The wrappers were named where they were made: the write changed nothing in them.
        #expect(media.allSatisfy { $0.value.preferredFilename == $0.key })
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
