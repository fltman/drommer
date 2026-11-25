import DrommerCore
import Foundation
import SwiftUI
import Testing
@testable import DrommerStage

@MainActor
@Suite struct StageTests {
    @Test func qrCodesAreMadeOnThisMac() throws {
        let image = try #require(QRImage.make("https://example.com"))
        #expect(image.size.width > 200 && image.size.width == image.size.height)
        // Kept in an NSCache, which may let it go under memory pressure (2026-11-25, a full run beside other
        // sessions' builds): what is promised is the same picture again, not the same object.
        #expect(QRImage.make("https://example.com")?.size == image.size)
    }

    @Test func mediaFilesOnlyAnswerForFilesThatExist() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "stage-media-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data([1]).write(to: folder.appending(path: "a.png"))
        let files = StageMediaFiles(folder: folder, files: ["m-a": "a.png", "m-b": "b.png"])
        #expect(files.url("m-a")?.lastPathComponent == "a.png")
        #expect(files.url("m-b") == nil && files.url("m-c") == nil)
    }

    @Test func everyBackgroundHasAPalette() {
        for style in DrommerCore.BackgroundStyle.allCases {
            let p = StageBackground.palette(style)
            #expect(style == .black ? p.lights.isEmpty : p.lights.count == 3)
        }
    }

    @Test func entrancesTakeWhatVisionAsks() {
        for t in TransitionStyle.allCases { #expect((0.5...0.9).contains(StageView.duration(t))) }
    }
}

@MainActor
@Suite struct TransitionRenderTests {
    let size = CGSize(width: 192, height: 108)

    var picture: some View {
        ZStack {
            LinearGradient(colors: [.blue, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(.white).frame(width: 40, height: 40).offset(x: 30, y: -10)
        }
        .frame(width: size.width, height: size.height)
    }

    func pixels<V: View>(_ v: V) -> [UInt8] {
        let r = ImageRenderer(content: v.frame(width: size.width, height: size.height).background(Color.black))
        r.scale = 1
        guard let cg = r.cgImage, let data = cg.dataProvider?.data else { return [] }
        return Array(Data(referencing: data))
    }

    func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 1 }
        return Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count * 255)
    }

    @Test func everyEffectStartsAndEndsOnThePicture() {
        let plain = pixels(picture)
        var middles: [TransitionStyle: [UInt8]] = [:]
        for e in [TransitionStyle.dissolve, .glide, .portal, .prism, .cinema, .particles] {
            for d in [1.0, -1.0] {
                let enteredDone = pixels(picture.modifier(StageEntrance(effect: e, progress: 1, direction: d, size: size, scale: 0.1)))
                let exitStart = pixels(picture.modifier(StageExit(effect: e, progress: 0, direction: d, size: size, scale: 0.1)))
                #expect(difference(enteredDone, plain) < 0.01, "\(e) \(d): the entrance ends on the picture")
                #expect(difference(exitStart, plain) < 0.01, "\(e) \(d): the exit starts from the picture")
            }
            let mid = pixels(picture.modifier(StageEntrance(effect: e, progress: 0.5, direction: 1, size: size, scale: 0.1)))
            #expect(difference(mid, plain) > 0.02, "\(e): halfway is visibly on its way")
            middles[e] = mid
        }
        let effects = Array(middles.keys)
        for i in effects.indices { for j in effects.indices where j > i {
            #expect(difference(middles[effects[i]]!, middles[effects[j]]!) > 0.01, "\(effects[i]) and \(effects[j]) look alike halfway")
        } }
    }
}

@MainActor
@Suite struct ParticleTests {
    @Test func theSwirlSamplesBothScenesAndCrossesBetweenThem() throws {
        let red = try #require(ParticleGrid.sample(Color(.sRGB, red: 1, green: 0, blue: 0))), blue = try #require(ParticleGrid.sample(Color(.sRGB, red: 0, green: 0, blue: 1)))
        #expect(red.cells.count == ParticleGrid.columns * ParticleGrid.rows)
        #expect(red.cells[0].x > 0.9 && red.cells[0].z < 0.1 && blue.cells[0].z > 0.9)
        let size = CGSize(width: 192, height: 108)
        func render(_ p: Double) -> [UInt8] {
            let r = ImageRenderer(content: ParticleSwirl(progress: p, direction: 1, from: red, to: blue).frame(width: size.width, height: size.height).background(Color.black))
            r.scale = 1
            guard let cg = r.cgImage, let d = cg.dataProvider?.data else { return [] }
            return Array(Data(referencing: d))
        }
        let start = render(0), middle = render(0.5), late = render(0.8)
        #expect(start.allSatisfy { $0 == 0 || $0 == 255 } || Set(start).count <= 2, "nothing of the swirl before it starts")
        #expect(Set(middle).count > 2 && middle != late, "it moves")
    }
}
