import Foundation
import Testing
@testable import DrommerStage

/// The terminal intro's key click (PLAN §2.4, presenter-2 `terminalSound.ts`, 2026-12-02): short, quiet, dying away,
/// the same for the same seed and a little different for another.
@Suite struct TerminalClickTests {
    func rms(_ s: ArraySlice<Float>) -> Double { (s.reduce(0) { $0 + Double($1 * $1) } / Double(max(1, s.count))).squareRoot() }

    @Test func aClickIsShortQuietAndDiesAway() {
        let s = TerminalClick.samples(seed: 1)
        #expect(s.count == Int(TerminalClick.sampleRate * 0.025))
        let peak = s.map { abs($0) }.max() ?? 0
        #expect(peak > 0.005 && peak < 0.25, "audible but quiet: peak \(peak)")
        let finite = s.allSatisfy { $0.isFinite }
        #expect(finite)
        let tenth = s.count / 10
        #expect(rms(s[..<tenth]) > 20 * rms(s[(s.count - tenth)...]), "loud at the start, nearly silent at the end")
    }

    @Test func theSameSeedGivesTheSameClickAndAnotherDiffers() {
        #expect(TerminalClick.samples(seed: 3) == TerminalClick.samples(seed: 3))
        #expect(TerminalClick.samples(seed: 3) != TerminalClick.samples(seed: 4))
    }
}
