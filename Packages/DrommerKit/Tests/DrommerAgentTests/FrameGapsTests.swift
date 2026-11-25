import Testing
@testable import DrommerAgent

@Suite struct FrameGapsTests {
    @Test func countsGapsByHowLongTheyAre() {
        var g = FrameGaps()
        var t = 0.0
        for _ in 0..<60 { g.frame(at: t); t += 1.0 / 60 }   // a smooth second
        #expect(g.frames == 60 && g.over50 == 0 && g.worstMs < 17.5)
        for gap in [0.060, 0.120, 0.300] { t += gap; g.frame(at: t) }   // three hitches, one of them a stop
        #expect(g.over50 == 3 && g.over100 == 2 && g.over250 == 1)
        #expect(abs(g.worstMs - 300) < 0.01)
    }

    @Test func aLongPauseIsNotAHitch() {
        var g = FrameGaps()
        g.frame(at: 10)
        g.frame(at: 70)   // the Mac slept for a minute
        g.frame(at: 70.016)
        #expect(g.pauses == 1 && g.over50 == 0 && g.worstMs < 17)
    }

    @Test func theFirstFrameAndATimeGoingBackCountNothing() {
        var g = FrameGaps()
        g.frame(at: 5)
        g.frame(at: 4)   // a new display link after a screen change starts its own clock
        g.frame(at: 4.016)
        #expect(g.frames == 3 && g.over50 == 0 && g.pauses == 0)
        #expect(g.json["frames"] as? Int == 3 && g.json["over50ms"] as? Int == 0)
    }
}
