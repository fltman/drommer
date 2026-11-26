import DrommerCore
import DrommerSession
import Foundation
import Testing
@testable import DrommerStage

/// The series rule on the stage: nothing flashes more than three times a second (WCAG 2.3.1), however fast the
/// speaker, the phone, a clicker or an agent moves the talk (FLASH-AND-STOP-REVIEW F1).
@Suite struct FlashTests {
    // MARK: The counter

    /// A square wave between black and white over `share` of a 100-cell picture, `hz` full cycles a second, sampled
    /// 60 times a second for three seconds.
    func wave(hz: Double, share: Double) -> [FlashCounter.Frame] {
        (0..<180).map { i in
            let t = Double(i) / 60
            let on = Int(t * hz * 2) % 2 == 0
            return FlashCounter.Frame(time: t, cells: (0..<100).map { Double($0) < share * 100 ? (on ? 1 : 0) : 0.5 })
        }
    }

    @Test func theCounterKnowsAFlashFromAFlicker() {
        #expect(FlashCounter.worstFlashesPerSecond(wave(hz: 2, share: 0.5)) <= 3)    // 2 a second over half: allowed
        #expect(FlashCounter.worstFlashesPerSecond(wave(hz: 4, share: 0.5)) > 3)     // 4 a second over half: not
        #expect(FlashCounter.worstFlashesPerSecond(wave(hz: 4, share: 0.01)) <= 3)   // 4 a second in 1 %: too small to count
    }

    @Test func smallOrBrightChangesAreNoFlash() {
        // 5 % steps, and changes between 0.85 and 1 (the darker isn't under 0.80): neither is a flash.
        let small = (0..<120).map { i in FlashCounter.Frame(time: Double(i) / 60, cells: [i % 4 < 2 ? 0.40 : 0.45]) }
        let bright = (0..<120).map { i in FlashCounter.Frame(time: Double(i) / 60, cells: [i % 4 < 2 ? 0.85 : 1.0]) }
        #expect(FlashCounter.worstFlashesPerSecond(small, area: 1) == 0)
        #expect(FlashCounter.worstFlashesPerSecond(bright, area: 1) == 0)
    }

    @Test func aFadeIsOneChange() {
        let fade = (0..<60).map { i in FlashCounter.Frame(time: Double(i) / 60, cells: [Double(i) / 59]) }
        #expect(FlashCounter.transitions(fade.map { ($0.time, $0.cells[0]) }).count == 1)
    }

    // MARK: The pacer

    struct Picture: Equatable, Sendable { var step: Int; var black: Bool = false; var insight = "" }
    static func counts(_ a: Picture, _ b: Picture) -> Bool { a.step != b.step || a.black != b.black }

    /// Twenty Nexts in one second (a clicker, the phone, an agent's goto), slides alternately white and black. Straight
    /// to the stage that is 20 changes, 10 flashes a second; through the pacer at most 3 changes in any second, ending on
    /// the 20th step.
    @Test func twentyNextsInASecondAreAtMostThreeChanges() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var pacer = StagePacer<Picture>(counts: Self.counts)
        var shownAt: [(Double, Int)] = []
        var straight: [(Double, Int)] = []
        var t = 0.0
        func run(until end: Double) {
            while t <= end + 1e-9 {
                if let f = pacer.tick(at: start + t) { shownAt.append((t, f.step)) }
                t += 1.0 / 120
            }
        }
        for n in 0...20 {
            let at = Double(n) * 0.05
            run(until: at)
            straight.append((at, n))
            if let f = pacer.offer(Picture(step: n), at: start + at) { shownAt.append((at, f.step)) }
        }
        run(until: 3)
        func luminance(_ changes: [(Double, Int)]) -> [FlashCounter.Frame] {
            // Instant cuts (Reduce Motion, the hardest case): the picture is the last step shown, white or black.
            (0..<240).map { i in
                let time = Double(i) / 60
                let step = changes.last { $0.0 <= time }?.1 ?? 0
                return FlashCounter.Frame(time: time, cells: [step % 2 == 0 ? 1 : 0])
            }
        }
        #expect(FlashCounter.worstFlashesPerSecond(luminance(straight), area: 1) > 3)   // without the pacer: the violation
        #expect(FlashCounter.worstFlashesPerSecond(luminance(shownAt), area: 1) <= 3)
        #expect(FlashCounter.mostInOneSecond(shownAt.map(\.0)) <= 3)
        #expect(shownAt.last?.1 == 20)
    }

    @Test func aSingleNextIsNeverDelayed() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var pacer = StagePacer<Picture>(counts: Self.counts)
        #expect(pacer.offer(Picture(step: 0), at: start)?.step == 0)
        #expect(pacer.offer(Picture(step: 1), at: start + 2)?.step == 1)          // after a quiet while: at once
        #expect(pacer.offer(Picture(step: 2), at: start + 2.4)?.step == 2)        // a third and more later: at once
        #expect(pacer.offer(Picture(step: 3), at: start + 2.5) == nil)            // sooner: waits
        #expect(pacer.wakeAt == start + 2.4 + StagePacer<Picture>.interval)
        #expect(pacer.tick(at: start + 2.6) == nil)
        #expect(pacer.tick(at: start + 2.75)?.step == 3)
    }

    @Test func blackoutOnAndOffWithinAThirdShowsNothing() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var pacer = StagePacer<Picture>(counts: Self.counts)
        _ = pacer.offer(Picture(step: 4), at: start)
        _ = pacer.offer(Picture(step: 4, black: true), at: start + 1)             // shown at once
        #expect(pacer.offer(Picture(step: 4), at: start + 1.1) == nil)            // off again too soon: waits
        #expect(pacer.offer(Picture(step: 4, black: true), at: start + 1.2) == nil)
        #expect(pacer.tick(at: start + 1.4) == nil)                               // on, off, on: still on, nothing new
        #expect(pacer.shown?.black == true)
    }

    @Test func whatCantFlashShowsAtOnceOrTravelsWithTheWaitingChange() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        var pacer = StagePacer<Picture>(counts: Self.counts)
        _ = pacer.offer(Picture(step: 1), at: start)
        #expect(pacer.offer(Picture(step: 1, insight: "An insight"), at: start + 0.1)?.insight == "An insight")
        #expect(pacer.offer(Picture(step: 2, insight: "An insight"), at: start + 0.2) == nil)
        #expect(pacer.offer(Picture(step: 2, insight: "Another"), at: start + 0.25) == nil)
        #expect(pacer.tick(at: start + 0.4) == Picture(step: 2, insight: "Another"))
    }

    // MARK: Sound follows the picture

    /// Four steps, the last a film that plays by itself; offered as the session makes them.
    static func filmTalk() -> [StageFrame] {
        (0..<4).map { i in
            let film = i == 3 || i == 1
            let slide = StageSlide(SlideContent(title: "Step \(i)", media: film ? .video(asset: "m-film\(i)", autoplay: true, startLabel: "") : nil))
            let s = StageState(step: i, count: 4, epoch: i, version: 0, blackout: false, insight: "", slide: slide,
                               videoPlaying: film, videoWaiting: false, background: Background(), transition: .dissolve)
            return StageFrame(stage: s, transition: .dissolve, poll: nil)
        }
    }

    /// Cues the stage's player hears: one per frame shown, in time.
    static func cues(offers: [(Double, Int)], until end: Double) -> [(Double, FilmCue?)] {
        let start = Date(timeIntervalSinceReferenceDate: 0), frames = filmTalk()
        var pacer = StagePacer<StageFrame>(counts: StageFrame.counts)
        var heard: [(Double, FilmCue?)] = [], t = 0.0, next = 0
        while t <= end {
            if let f = pacer.tick(at: start + t) { heard.append((t, f.film)) }
            while next < offers.count, offers[next].0 <= t + 1e-9 {
                if let f = pacer.offer(frames[offers[next].1], at: start + offers[next].0) { heard.append((offers[next].0, f.film)) }
                next += 1
            }
            t += 1.0 / 120
        }
        return heard
    }

    /// Three quick Nexts to a film step: no sound until the stage shows that step.
    @Test func aFilmSoundsOnlyWhenTheStageShowsIt() {
        let heard = Self.cues(offers: [(0, 0), (1.0, 1), (1.05, 2), (1.1, 3)], until: 2)
        let firstSound = heard.first { $0.1?.asset == "m-film3" && $0.1?.playing == true }
        #expect(firstSound != nil)
        #expect((firstSound?.0 ?? 0) >= 1.35 - 1e-9)   // the stage showed step 3 at the end of the wait, not at the press
    }

    /// Step 1 is a film, skipped while a change waited: it never sounds.
    @Test func aFilmStepSkippedWhileWaitingNeverSounds() {
        let heard = Self.cues(offers: [(0, 0), (0.2, 1), (0.25, 2)], until: 2)
        #expect(!heard.contains { $0.1?.asset == "m-film1" })
        #expect(heard.last.map { $0.1 == nil } == true)   // it ends on step 2, without a film
    }

    /// What counts on the real stage: a new slide, blackout, results, the poll plate, the easter egg; an insight doesn't.
    @Test func whatCountsOnTheStage() {
        let s = StageState(step: 0, count: 3, epoch: 0, version: 0, blackout: false, insight: "", slide: StageSlide(SlideContent(title: "A")),
                           videoPlaying: false, videoWaiting: false, background: Background(), transition: .dissolve)
        let a = StageFrame(stage: s, transition: .dissolve, poll: nil)
        var b = a
        b.stage.insight = "Said"
        #expect(!StageFrame.counts(a, b))
        b = a; b.stage.blackout = true
        #expect(StageFrame.counts(a, b))
        b = a; b.stage.step = 1
        #expect(StageFrame.counts(a, b))
        b = a; b.stage.glitchStartedAt = Date()
        #expect(StageFrame.counts(a, b))
        let plate = StagePoll(joinLink: nil, code: "ABC123", open: true, total: 2, counts: nil)
        var results = plate
        results.counts = [1, 1]
        #expect(StageFrame.counts(StageFrame(stage: s, transition: .dissolve, poll: plate), StageFrame(stage: s, transition: .dissolve, poll: results)))
    }
}

/// The stage window's pacer is let go when the window goes, even if its callback holds it (the leak of 2026-11-26: the
/// stage window's onShow captured the view and, through its @State, the pacer itself).
@MainActor
@Suite struct PacerLetGoTests {
    @Test func aStoppedPacerIsLetGoEvenIfItsCallbackHoldsIt() {
        weak var gone: PacedStage?
        do {
            let pacer = PacedStage()
            pacer.onShow = { _ in _ = pacer }   // the worst case: the callback holds the pacer
            let s = StageState(step: 0, count: 1, epoch: 0, version: 0, blackout: false, insight: "", slide: nil,
                               videoPlaying: false, videoWaiting: false, background: Background(), transition: .dissolve)
            pacer.offer(StageFrame(stage: s, transition: .dissolve, poll: nil))
            pacer.stop()
            gone = pacer
        }
        #expect(gone == nil)
    }

    @Test func withoutStopTheSameCaptureKeepsItAlive() {
        // What the leak was: proves the test above would catch a capture like it.
        weak var kept: PacedStage?
        do {
            let pacer = PacedStage()
            pacer.onShow = { _ in _ = pacer }
            kept = pacer
        }
        #expect(kept != nil)
        kept?.stop()        // let it go again
        #expect(kept == nil)
    }
}
