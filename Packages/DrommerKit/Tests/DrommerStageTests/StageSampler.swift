import CoreGraphics
import SwiftUI
@testable import DrommerStage

/// Renders a stage view small and reads it back as a grid of luminance and of redness, for the flash tests: a test
/// sets the effect's time or progress itself for every sample (60 a second), never the clock.
@MainActor
enum StageSampler {
    static let width = 192, height = 108, columns = 32, rows = 18

    static func sample<V: View>(_ view: V, at time: Double) -> (luminance: FlashCounter.Frame, red: FlashCounter.Frame)? {
        let r = ImageRenderer(content: view.frame(width: CGFloat(width), height: CGFloat(height)))
        r.scale = 1
        guard let cg = r.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bw = width / columns, bh = height / rows
        var lum: [Double] = [], red: [Double] = []
        for row in 0..<rows {
            for col in 0..<columns {
                var (r, g, b) = (0.0, 0.0, 0.0)
                for y in row * bh..<(row + 1) * bh {
                    for x in col * bw..<(col + 1) * bw {
                        let o = (y * width + x) * 4
                        r += Double(bytes[o]) / 255; g += Double(bytes[o + 1]) / 255; b += Double(bytes[o + 2]) / 255
                    }
                }
                let n = Double(bw * bh)
                (r, g, b) = (r / n, g / n, b / n)
                lum.append(FlashCounter.luminance(r: r, g: g, b: b))
                red.append(FlashCounter.redness(r: FlashCounter.linear(r), g: FlashCounter.linear(g), b: FlashCounter.linear(b)))
            }
        }
        return (FlashCounter.Frame(time: time, cells: lum), FlashCounter.Frame(time: time, cells: red))
    }
}
