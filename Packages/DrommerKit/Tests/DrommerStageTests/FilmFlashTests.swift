import AVFoundation
import Foundation
import Testing
@testable import DrommerStage

/// FLASH-AND-STOP-REVIEW F4: a film of the person's own that flashes is found (and where), a calm one isn't. The
/// films are invented here: frames of flat grey written with AVAssetWriter.
@Suite struct FilmFlashTests {
    /// `seconds` at 30 frames a second, each frame one grey level from `level(frame)`.
    static func film(seconds: Double, _ level: @escaping (Int) -> UInt8) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-flash-\(UUID().uuidString).mov")
        let (w, h, fps) = (128, 72, Int32(30))
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for i in 0..<Int(seconds * Double(fps)) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let pb = buffer else { Issue.record("no pixel buffer"); break }
            CVPixelBufferLockBaseAddress(pb, [])
            let v = level(i)
            if let base = CVPixelBufferGetBaseAddress(pb) {
                let bytes = CVPixelBufferGetBytesPerRow(pb) * h
                memset(base, Int32(v), bytes)   // B, G, R and A alike: a flat grey
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        return url
    }

    @Test func aFilmThatFlashesIsFoundAndWhere() async throws {
        // Two calm seconds, then black and white every 3 frames (5 flashes a second) for two.
        let url = try await Self.film(seconds: 4) { i in i < 60 ? 128 : (i / 3 % 2 == 0 ? 0 : 255) }
        defer { try? FileManager.default.removeItem(at: url) }
        let f = try #require(await FilmFlashCheck.check(url))
        #expect(f.flashes && f.flashesPerSecond >= 4)
        #expect((f.at ?? 0) > 2 && (f.at ?? 9) < 3.2)
    }

    @Test func aCalmFilmIsNot() async throws {
        // Up from black to white and back down once a second: one flash a second.
        let url = try await Self.film(seconds: 4) { i in i % 30 < 15 ? UInt8(i % 30 * 17) : 255 - UInt8(i % 30 - 15) * 17 }
        defer { try? FileManager.default.removeItem(at: url) }
        let f = try #require(await FilmFlashCheck.check(url))
        #expect(!f.flashes)
        #expect(f.at == nil)
    }

    @Test func notAFilmIsNil() async {
        let url = FileManager.default.temporaryDirectory.appending(path: "drommer-not-a-film-\(UUID().uuidString).mov")
        try? Data("not a film".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(await FilmFlashCheck.check(url) == nil)
    }

    /// The streaming count agrees with the whole-sequence one.
    @Test func theStreamCountsLikeTheWhole() {
        let frames = (0..<180).map { i in FlashCounter.Frame(time: Double(i) / 60, cells: (0..<100).map { c in c < 50 ? (Int(Double(i) / 60 * 8) % 2 == 0 ? 1 : 0) : 0.5 }) }
        var s = FlashCounter.Stream(cells: 100)
        for f in frames { s.add(f) }
        #expect(s.worstFlashesPerSecond == FlashCounter.worstFlashesPerSecond(frames))
        #expect(s.firstOver != nil)
    }
}
