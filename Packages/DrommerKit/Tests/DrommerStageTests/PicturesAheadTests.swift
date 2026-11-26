import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import DrommerStage

/// The stage's pictures decoded at screen size, ahead of time on another thread, so that drawing them as a slide
/// comes on is only drawing (the 250-slide run's hitches at Next); and the step timer that measures it.
/// Serialized: these tests share the app-wide ImageCache, and a Stop in one (StagePictures.empty) emptied it under the
/// other when they ran in parallel suites (seen in the gate 2026-11-26: "Expectation failed: ImageCache.cached(url)").
@MainActor
@Suite(.serialized) struct PicturesAheadTests {
    /// An invented JPEG, `w`×`h`, a gradient.
    static func jpeg(_ w: Int, _ h: Int) throws -> URL {
        let ctx = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let colours = [CGColor(red: 0.1, green: 0.2, blue: 0.6, alpha: 1), CGColor(red: 0.9, green: 0.7, blue: 0.2, alpha: 1)]
        ctx.drawLinearGradient(try #require(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours as CFArray, locations: [0, 1])),
                               start: .zero, end: CGPoint(x: w, y: h), options: [])
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-picture-\(UUID().uuidString).jpg")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), [kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }

    @Test func aPictureIsDecodedAtTheScreensSizeNeverLarger() throws {
        let big = try Self.jpeg(4000, 2000), small = try Self.jpeg(800, 450)
        defer { try? FileManager.default.removeItem(at: big); try? FileManager.default.removeItem(at: small) }
        let b = try #require(ImageCache.decode(big, maxPixelSize: 1920)?.image)
        #expect(b.width == 1920 && b.height == 960)   // the longest side to the screen's, the shape kept
        let s = try #require(ImageCache.decode(small, maxPixelSize: 1920)?.image)
        #expect(s.width == 800 && s.height == 450)    // never enlarged
        #expect(ImageCache.decode(URL(fileURLWithPath: "/nonexistent.jpg"), maxPixelSize: 1920) == nil)
    }

    @Test func theComingStepsPicturesAreReadyBeforeTheyAreDrawn() async throws {
        let url = try Self.jpeg(2400, 1350)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(!ImageCache.cached(url))
        let tasks = StagePictures.prefetch([url, url])   // asked twice: decoded once
        #expect(tasks.count == 1)
        for t in tasks { await t.value }
        #expect(ImageCache.cached(url))               // drawing it now decodes nothing
        let i = try #require(ImageCache.image(url))
        #expect(i.size.width > 0 && max(i.size.width, i.size.height) <= CGFloat(ImageCache.maxPixelSize))
        #expect(StagePictures.prefetch([url]).isEmpty)   // already there
    }

    @Test func theStepTimerRecordsOnlyWhenOn() {
        let off = StepTimings()
        off.measure("journal") { _ = 1 }
        #expect(off.json.isEmpty)
        let on = StepTimings()
        on.enabled = true
        on.measure("journal") { Thread.sleep(forTimeInterval: 0.01) }
        on.measure("journal") { _ = 1 }
        let j = on.json["journal"] as? [String: Any]
        #expect(j?["count"] as? Int == 2 && (j?["worstMs"] as? Double ?? 0) >= 9)
    }

    // Moved here from PictureCacheTests: it empties the shared cache, so it runs in this serialized suite.
    @Test func stopPresentingLetsTheStagesPicturesGo() async throws {
        let picture = try Self.jpeg(1600, 900)
        defer { try? FileManager.default.removeItem(at: picture) }
        for t in StagePictures.prefetch([picture]) { await t.value }
        #expect(ImageCache.cached(picture) && ImageCache.cachedBytes > 0)
        StagePictures.empty()
        #expect(!ImageCache.cached(picture) && ImageCache.cachedBytes == 0)
    }
}
