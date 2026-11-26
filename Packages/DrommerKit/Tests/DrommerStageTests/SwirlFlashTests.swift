import Foundation
import SwiftUI
import Testing
@testable import DrommerStage

/// FLASH-AND-STOP-REVIEW F2: Particle Swirl between the hardest pairs of pictures, drawn at 60 samples a second over
/// its 0.9 s and read at the size of one particle (so small flickering spots add up rather than average away). A cell
/// that light and dark particles sweep past changed back and forth 11 times a second before the swirl was calmed.
@MainActor
@Suite struct SwirlFlashTests {
    static let n = ParticleGrid.columns * ParticleGrid.rows

    static func grid(_ white: (Int, Int) -> Bool) -> ParticleGrid {
        ParticleGrid(cells: (0..<n).map { i in
            let v: Float = white(i % ParticleGrid.columns, i / ParticleGrid.columns) ? 1 : 0
            return SIMD4(v, v, v, 1)
        })
    }

    /// Black text on white (dark strokes in rows), a one-cell chessboard, and stripes eight cells wide.
    static let pairs: [(String, ParticleGrid, ParticleGrid)] = [
        ("text", grid { x, y in !(y % 6 < 2 && x % 7 < 5) }, grid { x, y in y % 6 < 2 && x % 7 < 5 }),
        ("chessboard", grid { x, y in (x + y) % 2 == 0 }, grid { x, y in (x + y) % 2 == 1 }),
        ("stripes", grid { x, _ in x / 8 % 2 == 0 }, grid { x, _ in x / 8 % 2 == 1 }),
    ]

    /// The calming keeps every particle within the bounds that make a flash impossible, and keeps a colourful
    /// pair's hues when their luminance is already close.
    @Test func theCalmedColoursStayWithinTheBounds() {
        for (_, a, b) in Self.pairs {
            let (ca, cb, field) = ParticleGrid.calmed(a, b)
            func lum(_ c: SIMD4<Float>) -> Double {
                FlashCounter.luminance(r: Double(c.x / max(c.w, 0.001)), g: Double(c.y / max(c.w, 0.001)), b: Double(c.z / max(c.w, 0.001)))
            }
            let m = FlashCounter.luminance(r: Double(field.x), g: Double(field.y), b: Double(field.z))
            for c in ca.cells + cb.cells where c.w > 0.02 { #expect(abs(lum(c) - m) < 0.05) }
        }
        // Blue and teal of about the same luminance, no saturated red: left as they are.
        let blue = ParticleGrid(cells: Array(repeating: SIMD4(0.2, 0.3, 0.9, 1), count: Self.n))
        let teal = ParticleGrid(cells: Array(repeating: SIMD4(0.1, 0.45, 0.45, 1), count: Self.n))
        let (cb, ct, _) = ParticleGrid.calmed(blue, teal)
        #expect(abs(cb.cells[0].z - 0.9) < 0.01 && abs(ct.cells[0].y - 0.45) < 0.01)
        // Saturated red against blue: drawn together until neither is a saturated red that could flash.
        let red = ParticleGrid(cells: Array(repeating: SIMD4(1, 0, 0, 1), count: Self.n))
        let (cr, _, _) = ParticleGrid.calmed(red, blue)
        let r = cr.cells[0]
        #expect(FlashCounter.redness(r: FlashCounter.linear(Double(r.x)), g: FlashCounter.linear(Double(r.y)), b: FlashCounter.linear(Double(r.z))) < 16)
    }

    @Test(arguments: [0, 1, 2])
    func theSwirlStaysUnderThreeFlashesASecond(pair: Int) {
        let (name, from, to) = Self.pairs[pair]
        var frames: [FlashCounter.Frame] = []
        let duration = StageView.duration(.particles), samples = Int(duration * 60)
        for i in 0...samples {
            let p = Double(i) / Double(samples)
            let view = ZStack { Color.black; ParticleSwirl(progress: p, direction: 1, from: from, to: to) }
            if let s = StageSampler.sample(view, at: p * duration, fine: true) { frames.append(s.luminance) }
        }
        #expect(frames.count == samples + 1)
        let worst = FlashCounter.worstFlashesPerSecond(frames)
        print("swirl \(name): worst \(worst) flashes a second over a quarter of a 10° field")
        // 11 a second before the swirl was calmed (2026-11-26 build turn); now the particles fly over the pair's mean colour.
        #expect(worst <= 3, "Particle Swirl between \(name) pictures: \(worst) flashes a second")
    }
}
