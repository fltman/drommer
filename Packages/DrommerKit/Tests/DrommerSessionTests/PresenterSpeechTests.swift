import Foundation
import Testing
import DrommerCore
@testable import DrommerSession

/// VoiceOver follows the talk (2026-12-01): what the presenter hears for each change, whatever made it.
@Suite struct PresenterSpeechTests {
    @Test func aStepChangeSaysItsNumberCountAndTitle() throws {
        let old = Session(presenting: presentedTalk())
        var s = old
        try s.apply(.next)
        #expect(PresenterSpeech.changes(from: old, to: s) == [.step(number: 2, count: 4, title: "Two")])
        let before = s
        try s.apply(.goto(3))
        #expect(PresenterSpeech.changes(from: before, to: s) == [.step(number: 4, count: 4, title: "Four")])
    }

    @Test func theFirstStateAndAnUnchangedOneSayNothing() throws {
        let s = Session(presenting: presentedTalk())
        #expect(PresenterSpeech.changes(from: nil, to: s).isEmpty)   // Present: the window shows the step
        var t = s
        t.setAnalyzing(true, error: nil)                            // a change the speaker needn't hear
        #expect(PresenterSpeech.changes(from: s, to: t).isEmpty)
    }

    @Test func holdBlackoutAndTheTimerSayWhatTheyAreNow() throws {
        let old = Session(presenting: presentedTalk())
        var s = old
        try s.apply(.hold)
        try s.apply(.blackout)
        try s.apply(.timer)
        #expect(PresenterSpeech.changes(from: old, to: s) == [.held(true), .blackout(true), .timer(running: true)])
        let on = s
        try s.apply(.hold)
        try s.apply(.blackout)
        try s.apply(.timer)
        #expect(PresenterSpeech.changes(from: on, to: s) == [.held(false), .blackout(false), .timer(running: false)])
    }

    @Test func aLibrarySlideByVoiceIsSaidAsOne() throws {
        let old = Session(presenting: presentedTalk())
        var s = old
        try s.openDetour(Detour(librarySlide: UUID(), title: "Team", query: "the team", steps: [SlideContent(title: "Team")]))
        #expect(PresenterSpeech.changes(from: old, to: s) == [.librarySlide(title: "Team")])
    }

    @Test func thePlannedTimesCuesComeOnceEachAsTheTimerPassesThem() {
        // A 20-minute talk: two minutes left at 18:00, the time up at 20:00.
        #expect(PresenterSpeech.timeCues(from: 1079.9, to: 1080.0, plannedMinutes: 20) == [.twoMinutesLeft])
        #expect(PresenterSpeech.timeCues(from: 1080.0, to: 1080.1, plannedMinutes: 20).isEmpty)
        #expect(PresenterSpeech.timeCues(from: 1199.9, to: 1200.0, plannedMinutes: 20) == [.timeUp])
        #expect(PresenterSpeech.timeCues(from: 1200.0, to: 1300.0, plannedMinutes: 20).isEmpty)
        // A jump past both (the timer was paused and the talk continued later) says only that the time is up.
        #expect(PresenterSpeech.timeCues(from: 0, to: 1250, plannedMinutes: 20) == [.timeUp])
        // A five-minute talk has no two-minute cue.
        #expect(PresenterSpeech.timeCues(from: 179, to: 181, plannedMinutes: 5).isEmpty)
    }
}
