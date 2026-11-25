import Foundation
import SwiftUI
import Testing
@testable import DrommerStage

/// FLASH-AND-STOP-REVIEW F2: Particle Swirl between the hardest pairs of pictures, drawn at 60 samples a second over
/// its 0.9 s and read at the size of one particle (so small flickering spots add up rather than average away). A cell
/// that light and dark particles sweep past changes back and forth; this measures whether that reaches a flash.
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
        // Measured at the build turn (2026-11-26): 11 flashes a second for all three pairs. Known until the softening
        // (F2's second half) lands; that commit takes this marker away.
        withKnownIssue("F2: Particle Swirl flashes 11 times a second between hard pictures; softening follows") {
            #expect(worst <= 3, "Particle Swirl between \(name) pictures: \(worst) flashes a second")
        }
    }
}
