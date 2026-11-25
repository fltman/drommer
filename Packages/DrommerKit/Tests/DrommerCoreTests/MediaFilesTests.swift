import Foundation
import Synchronization
import Testing
@testable import DrommerCore

/// The stage's media folders are filled from the saved package (a copy, a clone on APFS) rather than from bytes read
/// into memory; heavy points #2 (the Studio wrote all 250 photos at its first drawing) and #3 (Present wrote them all
/// before the presenter opened) of the 250-slide run.
@Suite struct MediaFilesTests {
    func folders() throws -> (root: URL, package: URL, cache: URL) {
        let root = FileManager.default.temporaryDirectory.appending(path: "drommer-mediafiles-\(UUID().uuidString)")
        let package = root.appending(path: "Talk.drommer/media"), cache = root.appending(path: "cache")
        for f in [package, cache] { try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true) }
        return (root, package, cache)
    }

    @Test func copiesFromTheSavedPackageWithoutReadingTheBytes() throws {
        let (root, package, cache) = try folders()
        defer { try? FileManager.default.removeItem(at: root) }
        try tinyPNG.write(to: package.appending(path: "dot.png"))
        var asked = 0
        #expect(MediaFiles.place("dot.png", in: cache, from: [package]) { asked += 1; return tinyPNG } == .copied)
        #expect(asked == 0)
        #expect(try Data(contentsOf: cache.appending(path: "dot.png")) == tinyPNG)
        #expect(MediaFiles.place("dot.png", in: cache, from: [package]) { asked += 1; return nil } == .already)
        #expect(asked == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: cache.path) == ["dot.png"])   // no half-written leftovers
    }

    @Test func newMediaIsWrittenFromItsBytes() throws {
        let (root, package, cache) = try folders()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(MediaFiles.place("new.png", in: cache, from: [package]) { tinyPNG } == .written)
        #expect(try Data(contentsOf: cache.appending(path: "new.png")) == tinyPNG)
        #expect(MediaFiles.place("none.png", in: cache, from: [package]) { nil } == .missing)
        #expect(MediaFiles.place("none.png", in: cache, from: []) { nil } == .missing)
        #expect(try FileManager.default.contentsOfDirectory(atPath: cache.path) == ["new.png"])
    }

    @Test func aFolderRemovedMeanwhileStaysGone() throws {
        let (root, package, cache) = try folders()
        defer { try? FileManager.default.removeItem(at: root) }
        try tinyPNG.write(to: package.appending(path: "dot.png"))
        try FileManager.default.removeItem(at: cache)   // Stop Presenting while the folder was filling
        #expect(MediaFiles.place("dot.png", in: cache, from: [package]) { tinyPNG } == .missing)
        #expect(!FileManager.default.fileExists(atPath: cache.path))
    }

    @Test func onlyPlainNames() throws {
        let (root, package, cache) = try folders()
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["", "../escape.png", "a/b.png", ".hidden.png"] {
            #expect(MediaFiles.place(name, in: cache, from: [package]) { tinyPNG } == .missing, "\(name)")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: cache.path).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "escape.png").path))
    }

    /// The presenting folder fills in the background while a step change puts the next slides' files there at once:
    /// the same file placed from both sides lands once, whole.
    @Test func theSameFileFromManyPlacesAtOnceLandsOnceWhole() throws {
        let (root, package, cache) = try folders()
        defer { try? FileManager.default.removeItem(at: root) }
        let big = Data((0..<2_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try big.write(to: package.appending(path: "big.jpg"))
        let results = Mutex([MediaFiles.Placed]())
        DispatchQueue.concurrentPerform(iterations: 8) { i in
            let r = MediaFiles.place("big.jpg", in: cache, from: i.isMultiple(of: 2) ? [package] : []) { big }
            results.withLock { $0.append(r) }
        }
        #expect(results.withLock { $0.allSatisfy { $0 != .missing } })
        #expect(try Data(contentsOf: cache.appending(path: "big.jpg")) == big)
        #expect(try FileManager.default.contentsOfDirectory(atPath: cache.path) == ["big.jpg"])
    }

    @Test func assetsInTheOrderTheTalkShowsThem() throws {
        let (t, a, a1, _, b) = sampleTalk()
        var talk = t
        talk.assets = ["m-unused", "m-b", "m-a", "m-a1"].map { MediaAsset(id: $0, kind: .image, name: $0, file: "\($0).png", bytes: 1, sha256: $0) }
        for (id, asset) in [(b, "m-b"), (a1, "m-a1"), (a, "m-a")] {
            talk = try talk.applying([.updateSlide(id: id, patch: patch { $0.media = .some(.image(asset: asset)) })])
        }
        #expect(talk.assetIDsInShowingOrder == ["m-a", "m-a1", "m-b", "m-unused"])
    }
}
