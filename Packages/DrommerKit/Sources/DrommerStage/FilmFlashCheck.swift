import AVFoundation
import Foundation

/// Whether a film the person put in the talk may flash more than three times a second (FLASH-AND-STOP-REVIEW F4).
/// Their own film, their own choice: Drömmer only says so (in the inspector and before presenting), never blocks or
/// changes it. Every frame up to 30 a second is read, in the background, and counted on a 32×18 grid like the stage's
/// own effects (general and red flashes).
public enum FilmFlashCheck {
    public struct Finding: Equatable, Sendable {
        /// The most flashes in one second over a quarter of a 10° field.
        public var flashesPerSecond: Double
        /// Where in the film it first goes over three, in seconds.
        public var at: Double?
        public var flashes: Bool { flashesPerSecond > 3 }
    }

    static let columns = 32, rows = 18

    /// nil when the film can't be read (no picture track, damaged) or the check was cancelled.
    public static func check(_ url: URL, maxFPS: Double = 30) async -> Finding? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else { return nil }
        let out = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        // add, startReading and copyNextSampleBuffer are deprecated in macOS 27 for outputProvider(for:), start() and
        // Provider.next(); they still work, and move over at a build turn where the new calls can be compiled step by
        // step (the documentation doesn't show how a frame's pixels come out of CMReadySampleBuffer).
        guard reader.canAdd(out) else { return nil }
        reader.add(out)
        guard reader.startReading() else { return nil }
        var lum = FlashCounter.Stream(cells: columns * rows), red = FlashCounter.Stream.red(cells: columns * rows)
        var last = -Double.infinity
        while let sample = out.copyNextSampleBuffer() {
            if Task.isCancelled { reader.cancelReading(); return nil }
            let t = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard t.isFinite, t - last >= 1 / maxFPS - 1e-6, let picture = CMSampleBufferGetImageBuffer(sample) else { continue }
            last = t
            let (l, r) = grid(picture)
            lum.add(FlashCounter.Frame(time: t, cells: l))
            red.add(FlashCounter.Frame(time: t, cells: r))
        }
        guard reader.status == .completed else { return nil }
        return Finding(flashesPerSecond: max(lum.worstFlashesPerSecond, red.worstFlashesPerSecond),
                       at: [lum.firstOver, red.firstOver].compactMap { $0 }.min())
    }

    /// Luminance and redness per cell, from 4×4 pixels spread over each cell.
    static func grid(_ picture: CVPixelBuffer) -> ([Double], [Double]) {
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let w = CVPixelBufferGetWidth(picture), h = CVPixelBufferGetHeight(picture), stride = CVPixelBufferGetBytesPerRow(picture)
        guard let base = CVPixelBufferGetBaseAddress(picture)?.assumingMemoryBound(to: UInt8.self), w > 0, h > 0 else {
            return (Array(repeating: 0, count: columns * rows), Array(repeating: 0, count: columns * rows))
        }
        var lum: [Double] = [], red: [Double] = []
        lum.reserveCapacity(columns * rows)
        red.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for col in 0..<columns {
                var (r, g, b) = (0.0, 0.0, 0.0)
                for sy in 0..<4 {
                    let y = min(h - 1, (row * 4 + sy) * h / (rows * 4) + h / (rows * 8))
                    for sx in 0..<4 {
                        let x = min(w - 1, (col * 4 + sx) * w / (columns * 4) + w / (columns * 8))
                        let o = y * stride + x * 4   // BGRA
                        b += Double(base[o]) / 255; g += Double(base[o + 1]) / 255; r += Double(base[o + 2]) / 255
                    }
                }
                (r, g, b) = (r / 16, g / 16, b / 16)
                lum.append(FlashCounter.luminance(r: r, g: g, b: b))
                red.append(FlashCounter.redness(r: FlashCounter.linear(r), g: FlashCounter.linear(g), b: FlashCounter.linear(b)))
            }
        }
        return (lum, red)
    }
}
