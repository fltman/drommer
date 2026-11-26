import CoreGraphics
import DrommerCore
import DrommerSession
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import DrommerAgent

/// A big invented talk (250 slides, 40 with two subslides, an image on every slide) built through the agent API,
/// written as a real package to build/perf/, and timed: building, saving, reading, presenting every step. Only with
/// DROMMER_PERF=1 (scripts/perf.sh); the package is what the GUI part opens.
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["DROMMER_PERF"] != nil)) struct PerfTests {
    static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../../build/perf").standardizedFileURL

    /// A 1280×720 JPEG that compresses like a photo (smooth colour with grain), different for every seed.
    static func photo(_ seed: Int) -> Data {
        let w = 1280, h = 720
        var g = SplitMix(state: UInt64(seed + 1))
        var px = [UInt8](repeating: 255, count: w * h * 4)
        let (r0, g0, b0) = (Int.random(in: 0...255, using: &g), Int.random(in: 0...255, using: &g), Int.random(in: 0...255, using: &g))
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 4, n = Int(g.next() & 31)
                px[i] = UInt8(clamping: (r0 + x / 8 + n) % 256)
                px[i + 1] = UInt8(clamping: (g0 + y / 6 + n) % 256)
                px[i + 2] = UInt8(clamping: (b0 + (x + y) / 12 + n) % 256)
            }
        }
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let out = NSMutableData()
        let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        CGImageDestinationFinalize(dest)
        return out as Data
    }

    func time<T>(_ label: String, _ report: inout [String], _ body: () throws -> T) rethrows -> T {
        let start = ContinuousClock.now
        let value = try body()
        let d = ContinuousClock.now - start
        report.append(label.padding(toLength: 46, withPad: " ", startingAt: 0) + String(format: "%9.1f ms", Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000))
        return value
    }

    @Test func bigTalk() throws {
        var report: [String] = []
        let c = Client()
        let id = c.newTalk()
        let doc = c.host.docs.first!

        let photos = time("make 250 photos (test only)", &report) { (0..<250).map(Self.photo) }
        report.append("photo bytes".padding(toLength: 46, withPad: " ", startingAt: 0) + String(format: "%9.1f MB", Double(photos.reduce(0) { $0 + $1.count }) / 1e6))

        let steps: [[String: Any]] = (0..<250).map { i in
            ["op": "slide_add", "params": ["fields": [
                "title": "Invented slide \(i + 1)", "accent": "with a second line",
                "notes": ["A first invented note for slide \(i + 1).", "A second, longer note that says a little more about what to say here."],
                "points": ["One", "Two", "Three"], "keywords": ["invented", "slide \(i + 1)"], "cue": "Now to slide \(i + 1)",
            ]]]
        }
        let r = time("agent: 250 slide_add in one request", &report) { c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": steps]) }
        #expect(r.status == 200)
        let assets = try time("agent: add 250 images", &report) { try photos.enumerated().map { try doc.addMedia($1, name: "photo-\($0).jpg", requestedBy: nil) } }
        let slides = doc.talk.slides
        let media: [[String: Any]] = slides.enumerated().map { i, s in
            ["op": "slide_update", "params": ["id": s.id.uuidString, "fields": ["media": ["kind": "image", "asset": assets[i].id]]]]
        }
        let r2 = time("agent: 250 slide_update (media)", &report) { c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": media]) }
        #expect(r2.status == 200)
        let subs: [[String: Any]] = slides.prefix(40).flatMap { s in
            (1...2).map { k in ["op": "slide_add", "params": ["parent": s.id.uuidString, "fields": ["title": "Subslide \(k)", "notes": ["A subslide note."]]]] as [String: Any] }
        }
        let r3 = time("agent: 80 subslides", &report) { c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": subs]) }
        report.append("subslides: \(r3.status == 200 ? "added" : "refused \(String(decoding: r3.body, as: UTF8.self).prefix(160))")")
        let talk = doc.talk

        let manifest = try time("manifest: encode", &report) { try TalkPackage.manifest(for: talk) }
        report.append("manifest size".padding(toLength: 46, withPad: " ", startingAt: 0) + String(format: "%9.1f KB", Double(manifest.count) / 1e3))
        _ = try time("manifest: decode", &report) { try TalkPackage.talk(fromManifest: manifest) }

        try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        let url = Self.out.appendingPathComponent("Big Invented Talk.drommer")
        try? FileManager.default.removeItem(at: url)
        let wrappers = doc.media.mapValues { FileWrapper(regularFileWithContents: $0) }
        try time("package: wrap + write to disk", &report) {
            try TalkPackage.wrapper(for: talk, media: wrappers).write(to: url, options: .atomic, originalContentsURL: nil)
        }
        let read = try time("package: read from disk (lazy media)", &report) { try TalkPackage.read(FileWrapper(url: url, options: [])) }
        #expect(read.talk.slides.count == 250)
        // A second save after a small edit, as autosave does it: the media read from disk handed back, written over
        // the same package (AppKit passes the old one as originalContentsURL so unchanged files can be kept).
        var edited = read.talk
        edited.settings.title = "Edited title"
        try time("package: save again after one small edit", &report) {
            try TalkPackage.wrapper(for: edited, media: read.media).write(to: url, options: .atomic, originalContentsURL: url)
        }
        // Heavy points #2 and #3: the stage's media folders (the Studio's cache, the presenting folder). Before: every
        // file read into memory and written; now: copied from the saved package (a clone on APFS), one slide's worth
        // for the Studio, all of them in the background for presenting.
        let fresh = try TalkPackage.read(FileWrapper(url: url, options: []))
        let stageDir = Self.out.appendingPathComponent("stage-media")
        func emptyStageDir() throws {
            try? FileManager.default.removeItem(at: stageDir)
            try FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
        }
        try emptyStageDir()
        try time("stage folder, before: read + write all 250", &report) {
            for a in talk.assets { try fresh.media[a.file]?.regularFileContents?.write(to: stageDir.appendingPathComponent(a.file), options: .atomic) }
        }
        try emptyStageDir()
        let sources = [url.appendingPathComponent(TalkPackage.mediaFolder)]
        _ = time("stage folder, now: one slide (Studio)", &report) {
            MediaFiles.place(talk.assets[0].file, in: stageDir, from: sources) { nil }
        }
        let presenting = PresentingMedia(folder: stageDir)
        time("present: folder ready for the stage", &report) {
            presenting.start(talk, sources: sources, bytes: { _ in nil })
        }
        // Waited for by watching the folder, not with await: an async bigTalk crashes the compiler in release
        // (swift-frontend, LLVM CoroSplit, 2026-11-26). The copy runs off the main thread, so this is its own time.
        let fillStart = ContinuousClock.now
        let wanted = Set(talk.assets.map(\.file))
        while Set((try? FileManager.default.contentsOfDirectory(atPath: stageDir.path)) ?? []).isSuperset(of: wanted) == false,
              ContinuousClock.now - fillStart < .seconds(60) {
            Thread.sleep(forTimeInterval: 0.005)
        }
        let fill = ContinuousClock.now - fillStart
        report.append("present: background copy of the rest".padding(toLength: 46, withPad: " ", startingAt: 0)
                      + String(format: "%9.1f ms", Double(fill.components.attoseconds) / 1e15 + Double(fill.components.seconds) * 1000))
        #expect(Set((try? FileManager.default.contentsOfDirectory(atPath: stageDir.path)) ?? []).count == talk.assets.count)
        var jump = Session(presenting: talk)
        try jump.apply(.goto(jump.steps.count - 1))
        time("present: jump to the last step (files placed)", &report) { presenting.prepare(jump) }
        presenting.stop()
        _ = time("package: touch every media file's bytes", &report) { read.media.values.reduce(0) { $0 + ($1.regularFileContents?.count ?? 0) } }

        var session = time("session: start presenting", &report) { Session(presenting: talk) }
        let count = session.steps.count
        report.append("steps: \(count)")
        _ = time("session: stage projection at every step", &report) {
            (0..<count).map { i -> Int in try? session.apply(.goto(i)); return session.stage.slide == nil ? 0 : 1 }
        }
        _ = time("session: Next through the whole talk", &report) {
            try? session.apply(.goto(0))
            for _ in 0..<count { try? session.apply(.next) }
        }
        let summary = time("agent: GET the document (250 slides)", &report) { c.call("GET", "/api/v1/documents/\(id)") }
        report.append("document JSON".padding(toLength: 46, withPad: " ", startingAt: 0) + String(format: "%9.1f KB", Double(summary.body.count) / 1e3))
        _ = time("agent: undo (whole-talk snapshot)", &report) { c.call("POST", "/api/v1/documents/\(id)/undo") }

        let text = report.joined(separator: "\n") + "\n"
        try text.write(to: Self.out.appendingPathComponent("report.txt"), atomically: true, encoding: .utf8)
        print(text)
    }
}
