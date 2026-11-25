import DrommerCore
import Foundation
import Testing
@testable import DrommerStage

@MainActor
@Suite struct StageTests {
    @Test func qrCodesAreMadeOnThisMac() throws {
        let image = try #require(QRImage.make("https://example.com"))
        #expect(image.size.width > 200 && image.size.width == image.size.height)
        #expect(QRImage.make("https://example.com") === image, "made once per text")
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
