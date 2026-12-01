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

    @Test func aNewInsightIsSaidOnceAndNotWhenItGoes() throws {
        let old = Session(presenting: presentedTalk())
        var s = old
        _ = s.applyAnalysis(Analysis(advance: false, insight: "AI needs **human review**."), epoch: s.state.epoch, utterance: "AI needs human review.")
        #expect(PresenterSpeech.changes(from: old, to: s) == [.insight("AI needs **human review**.")])
        let shown = s
        try s.apply(.clearInsight)
        #expect(PresenterSpeech.changes(from: shown, to: s).isEmpty)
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

/// The live insight's history on a step and its kind, as the session keeps them (2026-12-01).
@Suite struct InsightHistoryTests {
    func said(_ s: inout Session, _ text: String) { s.addTranscript(Transcript(text: text, source: .text, step: s.state.step)) }

    @Test func aRepeatOfTheShownInsightOrAnEarlierOneIsDropped() throws {
        var s = Session(presenting: presentedTalk())
        said(&s, "Agents can test their own work.")
        let applied = s.applyAnalysis(Analysis(advance: false, insight: "Agents can test **their own work**.", insightKind: .quote), epoch: s.state.epoch, utterance: "Agents can test their own work.")
        #expect(applied)
        #expect(s.state.insight == "Agents can test **their own work**." && s.state.insightKind == .quote)
        _ = s.applyAnalysis(Analysis(advance: false, insight: "A person checks the result.", insightKind: .statement), epoch: s.state.epoch, utterance: "x")
        #expect(s.state.insight == "A person checks the result.")
        // The first again, written differently: the same words, so it is dropped and the shown one stays.
        _ = s.applyAnalysis(Analysis(advance: false, insight: "agents can test their OWN work", insightKind: .quote), epoch: s.state.epoch, utterance: "x")
        #expect(s.state.insight == "A person checks the result.")
        #expect(s.state.shownInsights == ["Agents can test **their own work**.", "A person checks the result."])
    }

    @Test func aQuoteWhoseWordsWerentSaidOnThisStepIsShownAsAStatement() throws {
        var s = Session(presenting: presentedTalk())
        said(&s, "And a person still has to look at the result before it ships.")
        _ = s.applyAnalysis(Analysis(advance: false, insight: "A **person** looks before it ships.", insightKind: .quote), epoch: s.state.epoch, utterance: "And a person still has to look at the result before it ships.")
        #expect(s.state.insightKind == .statement)
        #expect(s.stage.insightKind == .statement)
    }

    @Test func theHistoryIsPerStepAndKeepsTheLatestEight() throws {
        var s = Session(presenting: presentedTalk())
        for i in 1...10 { _ = s.applyAnalysis(Analysis(advance: false, insight: "Point number \(i) here."), epoch: s.state.epoch, utterance: "") }
        #expect(s.state.shownInsights?.count == SessionState.shownInsightsKept && s.state.shownInsights?.first == "Point number 3 here.")
        try s.apply(.next)
        #expect(s.state.shownInsights == nil && s.state.insight.isEmpty && s.stage.insightKind == .insight)
        // Clearing the insight keeps the step's history: it still isn't repeated.
        _ = s.applyAnalysis(Analysis(advance: false, insight: "A new point here."), epoch: s.state.epoch, utterance: "")
        try s.apply(.clearInsight)
        _ = s.applyAnalysis(Analysis(advance: false, insight: "A new point here."), epoch: s.state.epoch, utterance: "")
        #expect(s.state.insight.isEmpty)
    }

    @Test func aJournalFromBeforeTheKindsStillReads() throws {
        var state = Session(presenting: presentedTalk()).state
        state.insight = "Old"
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as! [String: Any]
        json.removeValue(forKey: "insightKind")
        json.removeValue(forKey: "shownInsights")
        let old = try JSONDecoder().decode(SessionState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.insight == "Old" && old.insightKind == nil && old.shownInsights == nil)
    }
}
