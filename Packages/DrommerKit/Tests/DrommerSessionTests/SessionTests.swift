import Foundation
import Testing
import DrommerCore
@testable import DrommerSession

/// Three main slides; the second has two subslides; the third is disabled with a subslide of its own.
func presentedTalk() -> Talk {
    Talk(slides: [
        Slide(content: SlideContent(title: "One", notes: ["SECRET-NOTE"], sourceText: "SECRET-SOURCE")),
        Slide(content: SlideContent(title: "Two"), subslides: [Subslide(content: SlideContent(title: "Two a")),
                                                               Subslide(content: SlideContent(title: "Two b", enabled: false))]),
        Slide(content: SlideContent(title: "Skipped", enabled: false), subslides: [Subslide(content: SlideContent(title: "Skipped too"))]),
        Slide(content: SlideContent(title: "Four", question: "SECRET-QUESTION", cue: "SECRET-CUE")),
    ])
}

@Suite struct SessionTests {
    /// The presenter's step menu (2026-12-01): every step's own content in presenting order, skipped ones left out,
    /// and choosing one is `goto`, which leaves a library slide shown by voice.
    @Test func everyStepsContentForTheStepMenuAndGoingThere() throws {
        var s = Session(presenting: presentedTalk())
        #expect((0..<s.steps.count).map { s.content(ofStep: $0)?.title } == ["One", "Two", "Two a", "Four"])
        #expect(s.content(ofStep: 4) == nil && s.content(ofStep: -1) == nil)
        try s.openDetour(Detour(librarySlide: UUID(), title: "Team", query: "the team", steps: [SlideContent(title: "Team")]))
        #expect(s.content(ofStep: 0)?.title == "One")   // the talk's own, not the library slide on top
        try s.apply(.goto(2))
        #expect(s.state.step == 2 && s.state.detour == nil && s.currentContent?.title == "Two a")
    }

    /// What the stage needs as files now (heavy point #3: the presenting folder fills in the background, and a step
    /// change puts these there at once).
    @Test func theAssetsOfThisStepAndTheNextOnes() throws {
        let talk = Talk(slides: [
            Slide(content: SlideContent(title: "One", media: .image(asset: "m-1"))),
            Slide(content: SlideContent(title: "Two", backgroundFilm: "f-2"), subslides: [
                Subslide(content: SlideContent(title: "Two a", media: .image(asset: "m-2a"))),
                Subslide(content: SlideContent(title: "Two b", enabled: false, media: .image(asset: "m-off")))]),
            Slide(content: SlideContent(title: "Four", media: .image(asset: "m-1"))),
            Slide(content: SlideContent(title: "Five", media: .image(asset: "m-5"))),
        ])
        var s = Session(presenting: talk)
        #expect(s.assetIDs() == ["m-1", "f-2", "m-2a"])
        #expect(s.assetIDs(ahead: 0) == ["m-1"])
        #expect(s.assetIDs(ahead: 3) == ["m-1", "f-2", "m-2a"])   // the same one twice is named once
        try s.apply(.goto(3))
        #expect(s.assetIDs() == ["m-1", "m-5"])
        try s.apply(.goto(4))
        #expect(s.assetIDs() == ["m-5"])   // the last step: only its own
    }

    @Test func stepsSkipDisabledSlidesAndTheirSubslides() {
        let s = Session(presenting: presentedTalk())
        #expect(s.steps.count == 3 + 0 + 1)
        let titles = s.steps.map { s.talk.content(of: $0.subslide ?? $0.slide)!.title }
        #expect(titles == ["One", "Two", "Two a", "Four"])
    }

    @Test func navigationStaysInsideTheTalk() throws {
        var s = Session(presenting: presentedTalk())
        try s.apply(.prev)
        #expect(s.state.step == 0)
        for _ in 0..<10 { try s.apply(.next) }
        #expect(s.state.step == 3)
        #expect(throws: SessionError.self) { try s.apply(.goto(4)) }
        try s.apply(.goto(1))
        #expect(s.state.step == 1)
    }

    @Test func theSameCommandTwiceMovesOnce() throws {
        var s = Session(presenting: presentedTalk())
        #expect(try s.apply(.next, id: "tap-1"))
        #expect(try s.apply(.next, id: "tap-1") == false)
        #expect(s.state.step == 1)
    }

    @Test func showingSomethingNewMovesTheEpochAndClearsTheInsight() throws {
        var s = Session(presenting: presentedTalk())
        s.state.insight = "From answers to action"
        let e = s.state.epoch
        try s.apply(.next)
        #expect(s.state.epoch == e + 1 && s.state.insight.isEmpty)
        try s.apply(.hold)
        #expect(s.state.held && s.state.epoch == e + 2)
        let v = s.state.version
        try s.apply(.blackout)
        #expect(s.state.blackout && s.state.epoch == e + 2 && s.state.version == v + 1)
    }

    @Test func timerAddsUpRuns() throws {
        var s = Session(presenting: presentedTalk())
        let t0 = Date(timeIntervalSince1970: 1_000)
        try s.apply(.timer, at: t0)
        try s.apply(.timer, at: t0.addingTimeInterval(30))
        try s.apply(.timer, at: t0.addingTimeInterval(100))
        #expect(s.state.timer(at: t0.addingTimeInterval(110)) == 40)
    }

    /// presenter-2 parity (2026-12-02): the timer starts with the talk, and the presenter may show it on the stage, where
    /// only its numbers arrive; a journal from before the switch reads as not shown.
    @Test func theTimerStartsWithTheTalkAndCanBeShownOnTheStage() throws {
        let t0 = Date(timeIntervalSince1970: 1_000)
        var talk = presentedTalk()
        talk.settings.duration = 20
        var s = Session(presenting: talk, timerFrom: t0)
        #expect(s.state.runningSince == t0 && s.state.timer(at: t0.addingTimeInterval(12)) == 12)
        #expect(Session(presenting: talk).state.runningSince == nil, "without a start time it stays stopped")
        #expect(s.stage.timer == nil, "not on the stage until the presenter asks")
        let v = s.state.version, e = s.state.epoch
        try s.apply(.timerOnStage(true))
        #expect(s.stage.timer == StageTimer(elapsed: 0, runningSince: t0, plannedMinutes: 20))
        #expect(s.state.version == v + 1 && s.state.epoch == e, "showing the timer moves nothing")
        try s.apply(.timer, at: t0.addingTimeInterval(90))
        #expect(s.stage.timer == StageTimer(elapsed: 90, runningSince: nil, plannedMinutes: 20))
        #expect(s.stage.timer?.seconds(at: t0.addingTimeInterval(500)) == 90 && s.stage.timer?.over(at: t0) == false)
        #expect(StageTimer(elapsed: 1201, runningSince: nil, plannedMinutes: 20).over(at: t0))
        #expect(!StageTimer(elapsed: 5000, runningSince: nil, plannedMinutes: 0).over(at: t0), "no planned time, never over")
        try s.apply(.timerOnStage(false))
        #expect(s.stage.timer == nil)
        // A journal written before the switch existed.
        try s.apply(.timerOnStage(true))
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s.state)) as! [String: Any]
        json.removeValue(forKey: "timerOnStage")
        let old = try JSONDecoder().decode(SessionState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.timerOnStage == nil)
        // The stage's timer has exactly these fields.
        #expect(Set(Mirror(reflecting: StageTimer(elapsed: 0, runningSince: nil, plannedMinutes: 0)).children.compactMap(\.label))
                == ["elapsed", "runningSince", "plannedMinutes"])
    }

    /// Calm Motion (presenter-2 `motion`, 2026-12-02): the presenter's switch reaches the stage as `calm`, moves nothing
    /// else, survives a restart through the journal, and an older journal reads as off.
    @Test func calmMotionReachesTheStageAndTheJournal() throws {
        var s = Session(presenting: presentedTalk())
        #expect(!s.stage.calm)
        let step = s.state.step, e = s.state.epoch
        try s.apply(.calmMotion(true))
        #expect(s.stage.calm && s.state.step == step && s.state.epoch == e)
        let r = Session(resuming: JournalEntry(documentName: "Invented", talk: s.talk, state: s.state))
        #expect(r.stage.calm, "still calm after Continue the Talk")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s.state)) as! [String: Any]
        json.removeValue(forKey: "calmMotion")
        let old = try JSONDecoder().decode(SessionState.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.calmMotion == nil)
        try s.apply(.calmMotion(false))
        #expect(!s.stage.calm)
    }

    /// Start Over (presenter-2 `reset`, 2026-12-02): the first step, the timer from 0:00 and running, nothing said or
    /// shown on top; the presenter's stage choices, the mode and the commands already seen stay.
    @Test func startOverBeginsTheRehearsalAgainAndKeepsThePresentersChoices() throws {
        let t0 = Date(timeIntervalSince1970: 1_000)
        var s = Session(presenting: presentedTalk(), timerFrom: t0)
        try s.apply(.goto(2), id: "moved")
        try s.apply(.hold)
        try s.apply(.blackout)
        try s.apply(.timerOnStage(true))
        try s.apply(.calmMotion(true))
        try s.apply(.mode(.manual))
        s.state.insight = "Something said"
        s.state.coach = "SECRET-COACH"
        let id = s.state.id, epoch = s.state.epoch, version = s.state.version
        try s.apply(.startOver, at: t0.addingTimeInterval(300))
        #expect(s.state.step == 0 && !s.state.held && !s.state.blackout && s.state.insight.isEmpty && s.state.coach.isEmpty)
        #expect(s.state.runningSince == t0.addingTimeInterval(300) && s.state.elapsed == 0)
        #expect(s.state.timerOnStage == true && s.state.calmMotion == true && s.state.mode == .manual)
        #expect(s.state.id == id && s.state.epoch == epoch + 1 && s.state.version == version + 1)
        #expect(try s.apply(.next, id: "moved") == false, "a command already applied still doesn't run twice")
    }

    /// Next When the Film Ends (presenter-2's intro film, 2026-12-02): only this step's own film, only when the slide asks,
    /// and not while held, black, on a library slide, during the easter egg, or on the last step.
    @Test func aFilmEndingMovesOnOnlyWhenTheSlideAsksAndNothingHoldsIt() throws {
        let film = MediaAsset(id: "m-intro", kind: .video, name: "i.mp4", file: "i.mp4", bytes: 1, sha256: "i")
        var intro = SlideContent(title: "Intro", media: .video(asset: "m-intro", autoplay: true, startLabel: ""))
        intro.nextWhenFilmEnds = true
        var last = SlideContent(title: "Last film", media: .video(asset: "m-intro", autoplay: true, startLabel: ""))
        last.nextWhenFilmEnds = true
        var s = Session(presenting: Talk(assets: [film], slides: [Slide(content: intro), Slide(content: SlideContent(title: "Two")), Slide(content: last)]))
        #expect(s.movesOn(whenFilmEnds: "m-intro"))
        #expect(!s.movesOn(whenFilmEnds: "m-other"), "another film's end")
        try s.apply(.hold); #expect(!s.movesOn(whenFilmEnds: "m-intro")); try s.apply(.hold)
        try s.apply(.blackout); #expect(!s.movesOn(whenFilmEnds: "m-intro")); try s.apply(.blackout)
        try s.apply(.glitch); #expect(!s.movesOn(whenFilmEnds: "m-intro")); try s.apply(.glitchStop)
        #expect(s.movesOn(whenFilmEnds: "m-intro"))
        try s.apply(.goto(2))
        #expect(!s.movesOn(whenFilmEnds: "m-intro"), "the last step has nowhere to go")
        // A film slide that doesn't ask, and the field through the file format and back.
        var plain = intro; plain.nextWhenFilmEnds = false
        #expect(!Session(presenting: Talk(assets: [film], slides: [Slide(content: plain), Slide(content: SlideContent(title: "Two"))])).movesOn(whenFilmEnds: "m-intro"))
        let back = try JSONDecoder().decode(SlideContent.self, from: JSONEncoder().encode(intro))
        #expect(back.nextWhenFilmEnds)
        let old = try JSONDecoder().decode(SlideContent.self, from: Data(#"{"title": "Before 2026-12-02"}"#.utf8))
        #expect(!old.nextWhenFilmEnds)
    }

    @Test func resumingMovesTheEpochAndStopsTheTimer() throws {
        var s = Session(presenting: presentedTalk())
        let t0 = Date(timeIntervalSince1970: 1_000)
        try s.apply(.goto(2), id: "before-crash")
        try s.apply(.timer, at: t0)
        let entry = JournalEntry(documentName: "Invented", talk: s.talk, state: s.state)
        var r = Session(resuming: entry, at: t0.addingTimeInterval(65))
        #expect(r.state.step == 2)
        #expect(r.state.epoch == s.state.epoch + 1)
        #expect(r.state.runningSince == nil && r.state.elapsed == 65)
        // A command sent before the crash and retried after it still doesn't move twice.
        #expect(try r.apply(.next, id: "before-crash") == false)
    }

    @Test func journalSurvivesARestart() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drommer-journal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = Journal(folder: folder)
        #expect(journal.read() == .none)
        var s = Session(presenting: presentedTalk())
        try s.apply(.next)
        let entry = JournalEntry(savedAt: Date(timeIntervalSince1970: 2_000), documentName: "Invented", talk: s.talk, state: s.state)
        try journal.write(entry)
        #expect(Journal(folder: folder).read() == .entry(entry))
        try journal.clear()
        #expect(journal.read() == .none)
        try Data("{".utf8).write(to: journal.url)
        guard case .unreadable = journal.read() else { Issue.record("a damaged journal must be reported, not ignored"); return }
    }

    @Test func theStageNeverSeesPrivateFields() throws {
        var s = Session(presenting: presentedTalk())
        for step in 0..<s.steps.count {
            try s.apply(.goto(step))
            let json = String(decoding: try JSONEncoder().encode(s.stage), as: UTF8.self)
            #expect(!json.contains("SECRET"), "step \(step) leaked a private field: \(json)")
        }
        // The stage's slide type has exactly the public fields; a new field has to be added here on purpose.
        let keys = Set(Mirror(reflecting: StageSlide(SlideContent())).children.compactMap(\.label))
        #expect(keys == ["title", "accent", "showTitle", "media", "qr", "fullscreenMedia", "backgroundFilm", "videoBackdrop", "transition", "captions"])
        // And the stage's state likewise (insightKind 2026-12-01: how the public insight is drawn; timer 2026-12-02: the
        // talk's time when the presenter shows it).
        let state = Set(Mirror(reflecting: s.stage).children.compactMap(\.label))
        #expect(state == ["step", "count", "epoch", "version", "blackout", "insight", "insightKind", "slide", "videoPlaying", "videoWaiting",
                          "background", "transition", "glitchStartedAt", "terminalStartedAt", "timer", "calm"])
    }
}

@Suite struct FilmAndTransitionTests {
    func talk(autoplay: Bool) -> Talk {
        let film = MediaAsset(id: "m-f", kind: .video, name: "f.mp4", file: "f.mp4", bytes: 1, sha256: "f")
        return Talk(assets: [film], slides: [
            Slide(content: SlideContent(title: "Film", media: .video(asset: "m-f", autoplay: autoplay, startLabel: ""))),
            Slide(content: SlideContent(title: "After")),
        ])
    }

    @Test func aFilmWithoutAutoplayWaitsForNext() throws {
        var s = Session(presenting: talk(autoplay: false))
        #expect(s.videoWaiting && !s.videoPlaying && s.stage.videoWaiting)
        try s.apply(.next)
        #expect(s.state.step == 0 && s.videoPlaying)
        try s.apply(.video)
        #expect(!s.videoPlaying)
        try s.apply(.blackout); try s.apply(.video)
        #expect(!s.videoPlaying, "a black stage never plays")
        try s.apply(.blackout)
        try s.apply(.next)
        #expect(s.state.step == 1 && !s.state.videoStarted)
        try s.apply(.prev)
        #expect(s.videoWaiting, "going back, the film waits for its start again")
        #expect(throws: SessionError.self) { var t = s; try t.apply(.next); try t.apply(.next); try t.apply(.video) }
    }

    @Test func anAutoplayFilmPlaysAtOnce() {
        let s = Session(presenting: talk(autoplay: true))
        #expect(!s.videoWaiting && s.videoPlaying)
    }

    @Test func automaticTransitionsFollowPresenter2() {
        let a = SlideContent(title: "A"), q = SlideContent(title: "Q", qr: QRCode(url: "https://example.com"))
        let term = SlideContent(media: .terminal(prompt: "x", showThinking: true, autoAdvance: true))
        #expect(Transitions.resolve(style: .auto, from: a, to: a, sameSlide: true, chapter: 3) == .morph)
        #expect(Transitions.resolve(style: .auto, from: a, to: a, sameSlide: false, chapter: 0) == .cinema)
        #expect(Transitions.resolve(style: .auto, from: a, to: a, sameSlide: false, chapter: 6) == .glide)
        #expect(Transitions.resolve(style: .auto, from: a, to: q, sameSlide: false, chapter: 1) == .dissolve)
        #expect(Transitions.resolve(style: .portal, from: term, to: a, sameSlide: false, chapter: 1) == .dissolve)
        #expect(Transitions.resolve(style: .particles, from: a, to: SlideContent(media: .web(url: "https://example.com")), sameSlide: false, chapter: 1) == .dissolve)
        #expect(Transitions.resolve(style: .prism, from: a, to: a, sameSlide: true, chapter: 1) == .prism)
    }
}

@Suite struct VoiceStateTests {
    func session() -> Session { Session(presenting: presentedTalk()) }

    @Test func aSuggestionIsOnlyASuggestion() throws {
        var s = session()
        let applied = s.applyAnalysis(Analysis(advance: true, reason: "moving on"), epoch: s.state.epoch, utterance: "u1")
        #expect(applied)
        #expect(s.state.step == 0 && s.state.suggestion?.target == 1, "nothing moves by itself")
        try s.apply(.confirm)
        #expect(s.state.step == 1 && s.state.suggestion == nil)
    }

    @Test func aLateAnalysisIsDropped() throws {
        var s = session()
        let old = s.state.epoch
        try s.apply(.next)
        let applied = s.applyAnalysis(Analysis(advance: true, insight: "Too late"), epoch: old, utterance: "u")
        #expect(!applied)
        #expect(s.state.suggestion == nil && s.state.insight.isEmpty)
    }

    @Test func holdManualAndConfirmRules() throws {
        var s = session()
        try s.apply(.mode(.manual))
        s.applyAnalysis(Analysis(advance: true, insight: "From answers to action"), epoch: s.state.epoch, utterance: "u")
        #expect(s.state.suggestion == nil && s.state.insight == "From answers to action", "manual: insights yes, suggestions no")
        try s.apply(.mode(.assisted))
        s.applyAnalysis(Analysis(advance: true), epoch: s.state.epoch, utterance: "u")
        try s.apply(.hold)
        #expect(s.state.suggestion == nil)
        try s.apply(.confirm)
        #expect(s.state.step == 0, "confirm without a suggestion does nothing")
    }

    @Test func privateSupportNeverReachesTheStage() throws {
        var s = session()
        s.applyAnalysis(Analysis(advance: false, insight: "A point", coach: "SECRET-COACH", question: "SECRET-Q", answer: "SECRET-A"), epoch: s.state.epoch, utterance: "u")
        s.addTranscript(Transcript(text: "SECRET-TRANSCRIPT", source: .rehearsal, step: 0))
        let json = String(decoding: try JSONEncoder().encode(s.stage), as: UTF8.self)
        #expect(json.contains("A point") && !json.contains("SECRET"))
        try s.apply(.next)
        #expect(s.state.coach.isEmpty && s.state.insight.isEmpty, "a new picture starts clean")
    }

    @Test func aLibrarySlideByVoiceSitsOnTopOfTheTalk() throws {
        var s = session()
        try s.apply(.goto(1))
        try s.openDetour(Detour(librarySlide: UUID(), title: "Team", query: "the team", steps: [SlideContent(title: "Team"), SlideContent(title: "Team detail")]))
        #expect(s.currentContent?.title == "Team" && s.stage.slide?.title == "Team" && s.state.step == 1)
        s.applyAnalysis(Analysis(advance: true), epoch: s.state.epoch, utterance: "u")
        #expect(s.state.suggestion == nil, "no suggestions over a library slide")
        try s.apply(.next)
        #expect(s.currentContent?.title == "Team detail")
        try s.apply(.next)
        #expect(s.state.detour == nil && s.state.step == 1, "after its last step, back to the same step")
        try s.openDetour(Detour(librarySlide: UUID(), title: "Team", query: "q", steps: [SlideContent(title: "Team")]))
        try s.apply(.prev)
        #expect(s.state.detour == nil && s.state.step == 1, "back closes it")
        #expect(throws: SessionError.self) { var t = s; try t.openDetour(Detour(librarySlide: UUID(), title: "", query: "", steps: [])) }
    }

    @Test func transcriptsAreBounded() {
        var s = session()
        for i in 0..<70 { s.addTranscript(Transcript(text: "\(i)", source: .text, step: 0)) }
        #expect(s.state.transcripts.count == SessionState.keptTranscripts && s.state.transcripts.last?.text == "69")
    }
}

@Suite struct GlitchTests {
    /// WCAG 2.3.1: no second of the glitch has more than three changes of the bands, or more than three flashes.
    @Test func neverMoreThanThreeChangesOrFlashesInAnySecond() {
        let rate = 120.0
        let samples = Array(stride(from: 0.0, to: Glitch.duration, by: 1 / rate))
        var bandChanges: [Double] = [], flashStarts: [Double] = []
        for (i, t) in samples.enumerated() where i > 0 {
            if Glitch.tick(t) != Glitch.tick(samples[i - 1]) { bandChanges.append(t) }
            if Glitch.flash(t) && !Glitch.flash(samples[i - 1]) { flashStarts.append(t) }
        }
        for start in stride(from: 0.0, to: Glitch.duration, by: 0.05) {
            #expect(bandChanges.filter { $0 >= start && $0 < start + 1 }.count <= 3, "band changes in the second from \(start)")
            #expect(flashStarts.filter { $0 >= start && $0 < start + 1 }.count <= 3, "flashes in the second from \(start)")
        }
        #expect(!flashStarts.isEmpty && flashStarts.allSatisfy { Glitch.phase($0) == .surge }, "it still flashes, in the surge only")
    }

    @Test func startsOnceAndEndsWithANewPicture() throws {
        var s = Session(presenting: Talk(slides: [Slide(content: SlideContent(title: "A")), Slide(content: SlideContent(title: "B"))]))
        let t0 = Date(timeIntervalSince1970: 100)
        try s.apply(.glitch, at: t0)
        #expect(s.stage.glitchStartedAt == t0)
        try s.apply(.glitch, at: t0.addingTimeInterval(5))
        #expect(s.state.glitchStartedAt == t0, "a second press while it runs does nothing")
        try s.apply(.glitch, at: t0.addingTimeInterval(Glitch.duration + 1))
        #expect(s.state.glitchStartedAt == t0.addingTimeInterval(Glitch.duration + 1), "after it ends it can start again")
        try s.apply(.next)
        #expect(s.state.glitchStartedAt == nil)
        try s.apply(.glitch); try s.apply(.glitchStop)
        #expect(s.state.glitchStartedAt == nil)
        #expect(Glitch.phase(0) == .subtle && Glitch.phase(14) == .orb && Glitch.phase(51) == .recovery && Glitch.phase(57) == .done)
    }
}

@Suite struct TerminalTests {
    @Test func typedInReadableLinesWithMarks() {
        let f = Terminal.formatted("What if the <mark>assistant</mark> could do the work for us, all of it, this week?")
        #expect(f.text.split(separator: "\n").allSatisfy { $0.count <= Terminal.lineLength })
        #expect(f.segments.contains { $0.highlighted && $0.text == "assistant" })
        #expect(!f.text.contains("<mark>"))
        let long = Terminal.formatted(String(repeating: "x", count: 70))
        #expect(long.text.split(separator: "\n").map(\.count) == [32, 32, 6])
        #expect(Terminal.formatted("<b>not a mark</b>").text == "<b>not a mark</b>", "only paired <mark> means anything")
    }

    @Test func timingAsInPresenter2() {
        let p = "Hello there"   // 11 characters
        #expect(abs(Terminal.duration(p, thinking: true) - (0.55 + 5)) < 1e-9)
        #expect(abs(Terminal.duration(p, thinking: false) - (0.55 + 1)) < 1e-9)
        #expect(Terminal.frame(p, elapsed: 0.2, thinking: true) == .init(typed: 4, thinking: false, done: false))
        #expect(Terminal.frame(p, elapsed: 1, thinking: true) == .init(typed: 11, thinking: true, done: false))
        #expect(Terminal.frame(p, elapsed: 6, thinking: true).done)
    }

    @Test func startsOnceAndMovesOnByItselfUnlessHeld() throws {
        var s = Session(presenting: Talk(slides: [Slide(content: SlideContent(title: "Intro", media: .terminal(prompt: "Hi", showThinking: false, autoAdvance: true))),
                                                  Slide(content: SlideContent(title: "Next"))]))
        let t0 = Date(timeIntervalSince1970: 50)
        #expect(!s.terminalShouldAdvance(at: t0 + 100), "not before it has started")
        #expect(try s.apply(.terminalStart, at: t0))
        #expect(try !s.apply(.terminalStart, at: t0 + 1), "once per visit")
        #expect(s.stage.terminalStartedAt == t0)
        #expect(!s.terminalShouldAdvance(at: t0 + 1))
        #expect(s.terminalShouldAdvance(at: t0 + 1.2))
        try s.apply(.hold)
        #expect(!s.terminalShouldAdvance(at: t0 + 5))
        try s.apply(.hold); try s.apply(.next)
        #expect(s.state.terminalStartedAt == nil && !s.terminalShouldAdvance(at: t0 + 9))
        #expect(try !s.apply(.terminalStart), "a slide without a terminal doesn't start one")
    }
}

@Suite struct StageCaptionTests {
    @Test func theStageGetsTheChosenTrackOnly() throws {
        var film = MediaAsset(id: "m-f", kind: .video, name: "f.mp4", file: "f.mp4", bytes: 1, sha256: "f")
        film.captions = CaptionSet(language: "sv", engine: "e", cues: [Cue(start: 0, end: 2, text: "Hej")], translations: ["en": [Cue(start: 0, end: 2, text: "Hi")]])
        var c = SlideContent(title: "Film", media: .video(asset: "m-f", autoplay: true, startLabel: ""))
        let none = Session(presenting: Talk(assets: [film], slides: [Slide(content: c)]))
        #expect(none.stage.slide?.captions == nil, "no track chosen, no captions")
        c.captionTrack = "en"
        let en = Session(presenting: Talk(assets: [film], slides: [Slide(content: c)]))
        #expect(en.stage.slide?.captions?.first?.text == "Hi")
    }
}

/// The presenter's keys, and the keys a focused control keeps (Full Keyboard Access, VoiceOver).
@Suite struct PresenterKeyTests {
    @Test func theTalksKeysWithNothingFocused() {
        #expect(PresenterKeys.endsPresenting(keyCode: 53, focus: .none) && PresenterKeys.endsPresenting(keyCode: 53, focus: .button), "Esc ends presenting")
        #expect(!PresenterKeys.endsPresenting(keyCode: 53, focus: .text) && !PresenterKeys.endsPresenting(keyCode: 49, focus: .none), "a text field keeps its Esc; Space doesn't end")
        #expect(PresenterKeys.command(keyCode: 49, characters: " ", focus: .none) == .next)
        #expect(PresenterKeys.command(keyCode: 124, characters: nil, focus: .none) == .next)
        #expect(PresenterKeys.command(keyCode: 123, characters: nil, focus: .none) == .prev)
        // A held key gives one step (F1): the repeats of Next, Back and Black are dropped; the timer and hold aren't pictures.
        #expect(PresenterKeys.ignoresRepeat(.next) && PresenterKeys.ignoresRepeat(.prev) && PresenterKeys.ignoresRepeat(.blackout))
        #expect(!PresenterKeys.ignoresRepeat(.timer) && !PresenterKeys.ignoresRepeat(.hold))
        #expect(PresenterKeys.command(keyCode: 4, characters: "H", focus: .none) == .hold)
        #expect(PresenterKeys.command(keyCode: 18, characters: "1", focus: .none) == .glitch)
        #expect(PresenterKeys.command(keyCode: 0, characters: "a", focus: .none) == nil)
    }

    @Test func aFocusedControlKeepsItsKey() {
        #expect(PresenterKeys.command(keyCode: 49, characters: " ", focus: .button) == nil, "Space presses the focused button")
        #expect(PresenterKeys.command(keyCode: 124, characters: nil, focus: .button) == .next)
        #expect(PresenterKeys.command(keyCode: 124, characters: nil, focus: .adjustable) == nil, "arrows move the segmented control")
        #expect(PresenterKeys.command(keyCode: 4, characters: "h", focus: .text) == nil, "a text field keeps every key")
    }

    @Test func aClickerAlwaysMovesTheTalk() {
        for focus in [PresenterKeys.Focus.none, .button, .adjustable] {
            #expect(PresenterKeys.command(keyCode: 121, characters: nil, focus: focus) == .next)
            #expect(PresenterKeys.command(keyCode: 116, characters: nil, focus: focus) == .prev)
        }
    }
}
