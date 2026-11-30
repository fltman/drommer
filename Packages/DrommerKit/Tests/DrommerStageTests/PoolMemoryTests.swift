import AppKit
import Darwin
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import DrommerStage

/// Image work off the main thread and the memory it keeps (series COMFORT 80, from Glimmer's 8K exports that kept
/// 1.2 GB: Task.detached and long GCD work don't drain an autorelease pool). A measurement, not a check: the footprint
/// before and after ten runs of each kind of image work Drömmer does off the main thread, with and without a pool of
/// its own, and the film flash check over a minute of frames. Run on demand, under the build lock:
///   DROMMER_POOL_PROBE=1 sh ../../scripts/swift-test.sh --filter PoolMemoryTests     (in Packages/DrommerKit)
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["DROMMER_POOL_PROBE"] != nil))
struct PoolMemoryTests {
    static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }

    /// An invented 6000 × 4000 picture of coloured rectangles, as JPEG.
    static func bigJPEG() throws -> URL {
        let (w, h) = (6000, 4000)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for i in 0..<400 {
            ctx.setFillColor(red: CGFloat(i % 7) / 7, green: CGFloat(i % 11) / 11, blue: CGFloat(i % 13) / 13, alpha: 1)
            ctx.fill(CGRect(x: (i * 137) % w, y: (i * 251) % h, width: 300, height: 200))
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "pool-memory-\(UUID().uuidString).jpg")
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
        CGImageDestinationFinalize(dest)
        return url
    }

    func run(_ label: String, _ n: Int, _ job: @escaping @Sendable () -> Void) async {
        let before = Self.footprintMB()
        await Task.detached { for _ in 0..<n { job() } }.value
        let after = Self.footprintMB()
        try? await Task.sleep(for: .seconds(2))
        print(String(format: "MEMORY %-46@ before %7.1f MB  after %7.1f MB  (%+7.1f)  2 s later %7.1f MB",
                     label as NSString, before, after, after - before, Self.footprintMB()))
    }

    @Test func imageWorkOffTheMainThread() async throws {
        let url = try Self.bigJPEG(), data = try Data(contentsOf: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        _ = ImageCache.decode(url, maxPixelSize: 3840, in: space)   // the frameworks loaded first
        for round in 1...2 {
            await run("stage decode x10 (round \(round))", 10) { _ = ImageCache.decode(url, maxPixelSize: 3840, in: space) }
            await run("stage decode x10, a pool each (round \(round))", 10) {
                autoreleasepool { _ = ImageCache.decode(url, maxPixelSize: 3840, in: space) }
            }
            await run("NSImage(data:).isValid x10 (round \(round))", 10) { _ = NSImage(data: data)?.isValid }
            await run("NSImage(data:).isValid x10, a pool each (round \(round))", 10) { autoreleasepool { _ = NSImage(data: data)?.isValid } }
            await run("small JPEG for a service x10 (round \(round))", 10) {
                let src = CGImageSourceCreateWithData(data as CFData, nil)!
                let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                                                         kCGImageSourceThumbnailMaxPixelSize: 1600,
                                                                         kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)!
                let out = NSMutableData()
                let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, image, nil)
                CGImageDestinationFinalize(dest)
            }
        }
        let film = try await FilmFlashTests.film(seconds: 60) { UInt8($0 % 255) }
        defer { try? FileManager.default.removeItem(at: film) }
        for round in 1...2 {
            let before = Self.footprintMB()
            _ = await Task.detached { await FilmFlashCheck.check(film) }.value
            print(String(format: "MEMORY film flash check, 1800 frames (round %d)          before %7.1f MB  after %7.1f MB",
                         round, before, Self.footprintMB()))
        }
    }
}
