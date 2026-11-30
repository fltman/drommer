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

    /// Decoded into the stage screen's color space as premultiplied BGRA, so Core Animation draws it without a
    /// converted copy (which CoreGraphics kept in its image-data cache: 14 MB per Present/Stop, round 2 2026-11-27).
    @Test func aPictureIsDecodedIntoTheScreensColorSpaceAsCADrawsIt() throws {
        let url = try Self.jpeg(1280, 720)
        defer { try? FileManager.default.removeItem(at: url) }
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let image = try #require(ImageCache.decode(url, maxPixelSize: 3840, in: p3)?.image)
        #expect(image.width == 1280 && image.height == 720)
        #expect(image.colorSpace?.name == CGColorSpace.displayP3)
        #expect(image.bitsPerPixel == 32)
        let wanted: UInt32 = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        #expect(image.bitmapInfo.rawValue == wanted)
        // The colours come over (converted, not lost): the gradient's dark blue corner stays dark and blue.
        // (The gradient starts at CoreGraphics' origin, bottom left: the last row in memory.)
        let bytes = try #require(image.dataProvider?.data as Data?)
        let o = (image.height - 1) * image.bytesPerRow
        let (b, g, r) = (Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
        #expect(b > r && b > g && b < 230)
        // One already in that form is taken as it is.
        #expect(ImageCache.displayReady(image, in: p3) === image)
        // Without a color space, the picture as decoded.
        #expect(ImageCache.decode(url, maxPixelSize: 3840)?.image.colorSpace?.name != CGColorSpace.displayP3)
    }

    /// A Display P3 photo, pure P3 red (outside sRGB), as a JPEG with its profile.
    static func p3Red() throws -> URL {
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let ctx = try #require(CGContext(data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0, space: p3,
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(colorSpace: p3, components: [1, 0, 0, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 36))
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-p3-\(UUID().uuidString).jpg")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, try #require(ctx.makeImage()), [kCGImageDestinationLossyCompressionQuality: 1.0] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }

    static func firstPixel(_ image: CGImage) throws -> (r: Int, g: Int, b: Int) {
        let bytes = try #require(image.dataProvider?.data as Data?)
        return (Int(bytes[2]), Int(bytes[1]), Int(bytes[0]))   // BGRA
    }

    /// Wide gamut: a P3 photo keeps its red on a P3 screen, and on an sRGB screen is clamped to sRGB's reddest red
    /// (relative colorimetric), not washed out or tone-mapped.
    @Test func aWideGamutPictureIsKeptOnAWideScreenAndClampedOnANarrowOne() throws {
        let url = try Self.p3Red()
        defer { try? FileManager.default.removeItem(at: url) }
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3)), srgb = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let onP3 = try #require(ImageCache.decode(url, maxPixelSize: 3840, in: p3)?.image)
        let a = try Self.firstPixel(onP3)
        #expect(a.r > 245 && a.g < 15 && a.b < 15)
        let onSRGB = try #require(ImageCache.decode(url, maxPixelSize: 3840, in: srgb)?.image)
        #expect(onSRGB.colorSpace?.name == CGColorSpace.sRGB)
        let b = try Self.firstPixel(onSRGB)
        #expect(b.r > 240 && b.g < 60 && b.b < 60)
    }

    /// Deeper than 8 bits, or HDR: left as decoded, for CA (their depth and EDR highlights kept).
    @Test func aDeepOrHDRPictureIsLeftForCoreAnimation() throws {
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let deep = try #require(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 16, bytesPerRow: 0, space: p3,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        #expect(ImageCache.displayReady(deep, in: p3) == nil)
        let pq = try #require(CGColorSpace(name: CGColorSpace.itur_2100_PQ))
        let hdr = try #require(CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0, space: pq,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage())
        #expect(ImageCache.displayReady(hdr, in: p3) == nil)
    }

    /// The stage moved to another screen: the next pictures decode into that screen's color space.
    @Test func picturesDecodeForTheScreenTheStageMovedTo() async throws {
        let url = try Self.jpeg(320, 180)
        defer { try? FileManager.default.removeItem(at: url); StagePictures.follow(pixels: 3840, colorSpace: nil); StagePictures.empty() }
        StagePictures.empty()
        StagePictures.follow(pixels: 1920, colorSpace: try #require(CGColorSpace(name: CGColorSpace.sRGB)))
        StagePictures.follow(pixels: 3840, colorSpace: try #require(CGColorSpace(name: CGColorSpace.displayP3)))
        for t in StagePictures.prefetch([url]) { await t.value }
        let image = try #require(ImageCache.image(url))
        #expect(image.colorSpace?.name == CGColorSpace.displayP3)
        #expect(ImageCache.maxPixelSize == 3840)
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
        #expect(i.width > 0 && max(i.width, i.height) <= ImageCache.maxPixelSize)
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

    @Test func aResetForgetsTheStepsButKeepsRecording() {
        let t = StepTimings()
        t.enabled = true
        t.measure("present.windows") { Thread.sleep(forTimeInterval: 0.01) }
        t.reset()
        #expect(t.json.isEmpty)
        t.measure("present.windows") { _ = 1 }
        let j = t.json["present.windows"] as? [String: Any]
        #expect(j?["count"] as? Int == 1 && (j?["worstMs"] as? Double ?? 99) < 9)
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
