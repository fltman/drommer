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
        #expect(keys == ["title", "accent", "showTitle", "media", "qr", "fullscreenMedia", "backgroundFilm", "videoBackdrop", "transition"])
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
