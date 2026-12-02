import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI

/// The talk being presented (PLAN §2.3): the frozen talk, the session, the journal, the stage window on its screen,
/// the presenter window and the keys. Editing the talk in the Studio never reaches what is presented.
@MainActor
@Observable
final class PresentationController {
    static let shared = PresentationController()

    private(set) var session: Session?
    private(set) var documentName = ""
    private(set) var media = StageMediaFiles.none
    /// The entrance the last step change used.
    private(set) var transition: TransitionStyle = .dissolve
    /// Media the frozen talk names that couldn't be written for the stage (missing from the document).
    private(set) var missingMedia = 0
    /// Agents may move the talk (SIBLINGS §5): off at every start, visible in the presenter window.
    var allowAgentControl = false
    /// The last change a sibling or agent made, for the presenter window.
    var lastRequest: String?
    let player = StagePlayer()
    /// The stage's paced frames (F1). Offered here, from the session itself, at every change: when the stage window
    /// offered them from its own drawing, a film started within a step change's animation sometimes never reached the
    /// player (2026-12-02, caught by the pacer's trail: the start frame was never offered), and the film stayed at 0:00.
    let paced = PacedStage()
    @ObservationIgnored private var pollWatched = false
    /// The Mac's display stays awake while a talk is presented (Keynote's way; 2026-12-02: without it, a speaker talking
    /// on one slide past the display's sleep time, with nothing pressed, had the stage go dark). Also keeps App Nap off.
    @ObservationIgnored private var awake: NSObjectProtocol?
    /// The screen the stage fills (its display number), the one it lost mid-talk, and the watch on the Mac's screens.
    @ObservationIgnored private var stageDisplay: UInt32?
    @ObservationIgnored private var lostDisplay: UInt32?
    @ObservationIgnored private var screensWatch: NSObjectProtocol?
    /// The film cue the paced stage last showed (Debug's film-state reads it, with the player's own state).
    @ObservationIgnored private(set) var lastFilmCue: FilmCue?

    #if DEBUG
    /// Debug (e2e-present): the stage window tucked wholly under the presenter window, as when rehearsing in a window
    /// behind it; and whether macOS counts it as visible.
    func debugTuckStage() -> [String: Any] {
        guard let stage = stageWindow, let presenter = presenterWindow else { return ["tucked": false] }
        let p = presenter.frame
        stage.setFrame(NSRect(x: p.midX - 240, y: p.midY - 135, width: 480, height: 270), display: true)
        stage.order(.below, relativeTo: presenter.windowNumber)
        return ["tucked": true]
    }
    var debugStageVisible: Bool { stageWindow?.occlusionState.contains(.visible) ?? false }
    #endif
    /// The presenter's next-step preview's player: one, never playing. NextPreview made a new StagePlayer (an AVPlayer)
    /// at every drawing, and memory grew 10–28 MB with each Present/Stop.
    let previewPlayer = StagePlayer()
    /// The app is quitting: windows close without ending the talk, and the journal stays.
    @ObservationIgnored var quitting = false

    @ObservationIgnored private var stageWindow: NSWindow?
    @ObservationIgnored private var presenterWindow: NSWindow?
    @ObservationIgnored private var keyMonitor: Any?
    /// The stage window's screen changes (another screen, or its color space or scale): pictures decode for the new one.
    @ObservationIgnored private var screenWatch: [NSObjectProtocol] = []
    /// The presenting folder (heavy point #3): a few files at once, the rest copied from the saved package in the
    /// background, and before every change of session the step's own files (PresentingMedia). `show(_:)` is the one
    /// way a new session reaches the windows, so no path (keys, slide list, ⌘K, phone, agent, voice) skips it.
    @ObservationIgnored private lazy var presenting = PresentingMedia(folder: mediaFolder)
    #if DEBUG
    /// Debug only: no pictures decoded ahead, for e2e-perf's before-and-after.
    static var DrommerTestPrefetchOff = false
    /// Debug only, e2e-probe's bisect of the growth per Present (2026-11-28): the phone, polls, SMS and credits left
    /// out (POST /api/v1/debug/phone-off), and no presenter window (…/presenter-off), each from the next Present on.
    static var DrommerTestNoPhone = false
    static var DrommerTestNoPresenter = false
    /// Debug only, e2e-present-frame's A/B (AB=1): the presenter window built in the same turn as the stage, as before
    /// 2026-12-01 (POST /api/v1/debug/presenter-same-turn; …/presenter-after-commit is the way it is now).
    static var DrommerTestPresenterSameTurn = false
    #endif
    private static var phoneOn: Bool {
        #if DEBUG
        return !DrommerTestNoPhone
        #else
        return true
        #endif
    }
    private static var presenterOn: Bool {
        #if DEBUG
        return !DrommerTestNoPresenter
        #else
        return true
        #endif
    }
    /// The package Continue placed media from (a bookmark from the journal), held open while presenting.
    @ObservationIgnored private var resumedPackage: URL?

    var isPresenting: Bool { session != nil }

    static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appending(path: "Presenting")
    }
    let journal = Journal(folder: PresentationController.support)
    var mediaFolder: URL { Self.support.appending(path: "media") }

    // MARK: Starting and stopping

    /// When Present (or Continue) began, for the step timer's time until each window first appears.
    @ObservationIgnored private var presentStarted: ContinuousClock.Instant? { didSet { appeared = [] } }
    @ObservationIgnored private var appeared: Set<String> = []

    /// When the talk last changed step, and the talks whose timed autosave waits until Stop or a quiet minute
    /// (AutosaveHold; TalkDocument.autosave).
    @ObservationIgnored private(set) var lastStepChange: Date?
    @ObservationIgnored private let heldAutosaves = NSHashTable<TalkDocument>.weakObjects()
    @ObservationIgnored private var autosaveRelease: Task<Void, Never>?

    func holdAutosave(of document: TalkDocument) {
        heldAutosaves.add(document)
        releaseAutosavesWhenQuiet()
    }

    /// A minute (and a second) after the last step change, the held autosaves may go.
    private func releaseAutosavesWhenQuiet() {
        autosaveRelease?.cancel()
        guard heldAutosaves.count > 0 else { return }
        autosaveRelease = Task { [weak self] in
            try? await Task.sleep(for: .seconds(AutosaveHold.quiet + 1))
            guard !Task.isCancelled else { return }
            self?.releaseAutosaves()
        }
    }

    private func releaseAutosaves() {
        autosaveRelease?.cancel()
        autosaveRelease = nil
        let held = heldAutosaves.allObjects
        heldAutosaves.removeAllObjects()
        for d in held { d.scheduleAutosaving() }
    }

    /// When Play › Present asked for the check before presenting, for the step timer's present.preflightAppeared.
    @ObservationIgnored private var preflightStarted: ContinuousClock.Instant?

    func preflightAsked() { preflightStarted = ContinuousClock.now }

    /// The check before presenting is on screen: the time since it was asked for, and a signpost event (the A/B run's
    /// 799 ms from Play › Present to the stage had this part untimed).
    func preflightAppeared() {
        guard let started = preflightStarted else { return }
        preflightStarted = nil
        let d = ContinuousClock.now - started
        StepTimings.shared.record("present.preflightAppeared", ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        StepTimings.signposter.emitEvent("present.preflightAppeared")
    }

    /// A presenting window's first appearance: the time since Present began, and a signpost event for xctrace.
    func windowAppeared(_ name: String) {
        // Once per name and Present: a view that appears again later (the next preview between steps) isn't Present's.
        guard let started = presentStarted, appeared.insert(name).inserted else { return }
        let d = ContinuousClock.now - started
        StepTimings.shared.record(name, ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        StepTimings.signposter.emitEvent("present.windowAppeared")
    }

    /// Starts presenting a frozen copy of the document's talk on `screen` (nil: a window on this screen, for rehearsing).
    func start(_ document: TalkDocument, on screen: NSScreen?) {
        guard !isPresenting else { presenterWindow?.makeKeyAndOrderFront(nil); return }
        presentStarted = ContinuousClock.now
        (NSApp.delegate as? AppDelegate)?.dismissContinue()
        let talk = document.model.talk
        documentName = document.displayName
        StepTimings.shared.measure("present.media") {
            presenting.start(talk, sources: document.packageMedia, bytes: { [weak document] in document?.mediaData(file: $0) })
        }
        try? journal.writeSource(document.fileURL.flatMap {
            try? $0.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: nil, relativeTo: nil)
        })
        beginPacing()
        show(Session(presenting: talk, timerFrom: Date()))   // the timer starts with the talk, as in presenter-2
        allowAgentControl = false
        lastRequest = nil
        transition = .dissolve
        openWindows(on: screen)
        if Self.phoneOn { CreditsController.shared.start() }
        watchTerminal()
        afterChange()
        timeFirstCommit()
    }

    /// When the step timer is on: the time from Present to the end of the first Core Animation commit after it (a
    /// one-shot observer ordered just after Core Animation's own, 2 000 000), as present.firstCommit. What the first
    /// frame costs on the main thread beyond start() itself (PERFORMANCE-NOTES, the first frame at Present).
    private func timeFirstCommit() {
        guard StepTimings.shared.enabled, let started = presentStarted else { return }
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 2_000_001) { _, _ in
            let d = ContinuousClock.now - started
            StepTimings.shared.record("present.firstCommit", ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// Picks up after a crash or restart (the journal), on the stage screen if there is one.
    func resume(_ entry: JournalEntry) {
        presentStarted = ContinuousClock.now
        documentName = entry.documentName
        // The talk's package, if the bookmark still leads to it: what the background copy hadn't placed before the
        // crash is placed again from there (only what is found nowhere counts as missing).
        var stale = false
        if let data = journal.readSource(),
           let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale),
           url.startAccessingSecurityScopedResource() {
            resumedPackage = url
        }
        let s = Session(resuming: entry)
        presenting.resume(entry.talk, sources: resumedPackage.map { [$0.appending(path: TalkPackage.mediaFolder)] } ?? [], at: s)
        beginPacing()
        show(s)
        allowAgentControl = false
        openWindows(on: Self.defaultStageScreen)
        watchTerminal()   // after Continue too: a terminal intro moves on by itself, and the timer's cues are said
        afterChange()
    }

    func stop() {
        guard isPresenting else { return }
        VoiceController.shared.stop()
        PhoneController.shared.disconnect()
        PollController.shared.stop()
        SMSController.shared.stop()
        CreditsController.shared.stop()
        terminalWatch?.cancel()
        terminalWatch = nil
        terminalSound.stop()
        typedSeen = nil
        // Clear everything first: closing the presenter window calls back here (its delegate), and must find nothing to do.
        let stage = stageWindow, presenter = presenterWindow
        stageWindow = nil
        presenterWindow = nil
        session = nil
        paced.stop()
        paced.reset()
        if let awake { ProcessInfo.processInfo.endActivity(awake) }
        awake = nil
        allowAgentControl = false
        player.stop()
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        for o in screenWatch { NotificationCenter.default.removeObserver(o) }
        screenWatch = []
        screensWatch.map { NotificationCenter.default.removeObserver($0) }
        screensWatch = nil
        stageDisplay = nil
        lostDisplay = nil
        NSCursor.unhide()
        stage?.close()
        presenter?.close()
        // The windows' SwiftUI content goes now, whatever may still hold a window: its views, their timelines and
        // the stage's pictures are let go with it (memory grew with each Present/Stop).
        stage?.contentViewController = nil
        presenter?.contentViewController = nil
        previewPlayer.stop()
        try? journal.clear()
        lastStepChange = nil
        releaseAutosaves()   // what waited while presenting is autosaved now
        presenting.stop()
        StagePictures.empty()   // the decoded pictures go with the talk (332 MB stayed after Stop in the 250-slide run)
        media = .none
        missingMedia = 0
        resumedPackage?.stopAccessingSecurityScopedResource()
        resumedPackage = nil
    }

    /// The stage window moved to another screen, or its screen's color space or scale changed (a display profile picked,
    /// a projector plugged in): the next pictures decode for that screen. Those already decoded keep their own color
    /// space, so Core Animation converts them as before: right colors, only the converted copy CoreGraphics keeps.
    private func watchStageScreen(_ w: NSWindow) {
        for o in screenWatch { NotificationCenter.default.removeObserver(o) }
        screenWatch = [NSWindow.didChangeScreenNotification, NSWindow.didChangeBackingPropertiesNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { [weak w] _ in
                MainActor.assumeIsolated { if let screen = w?.screen { StagePictures.follow(screen) } }
            }
        }
    }

    /// The screen that isn't the one with the menu bar, when there is one.
    static var defaultStageScreen: NSScreen? {
        if UserDefaults.standard.bool(forKey: "DrommerStageInWindow") { return nil }
        let main = NSScreen.screens.first
        return NSScreen.screens.first { $0 != main }
    }

    /// The one way a new session reaches the windows: the stage's files for its step (and the next ones) are put in
    /// place first, then the session is set, animated or not. Every change of session goes through here.
    /// Whether the coming pictures are decoded ahead (always, but for e2e-perf's "before" round in Debug).
    private static var decodesAhead: Bool {
        #if DEBUG
        return !DrommerTestPrefetchOff   // POST /api/v1/debug/prefetch-off
        #else
        return true
        #endif
    }

    private func show(_ s: Session, animation: Animation? = nil) {
        let t = StepTimings.shared
        if session?.state.step != s.state.step || session?.state.detour != s.state.detour {
            lastStepChange = Date()
            releaseAutosavesWhenQuiet()   // the quiet minute starts again
        }
        let ahead = Self.decodesAhead
        let pictures: @Sendable ([String]) -> [String] = { ids in ids.filter { s.talk.asset($0)?.kind == .image } }
        // This step's files now; the next steps' on another thread, and their pictures decoded ahead once they are there.
        t.measure("prepare") {
            presenting.prepare(s) { [weak self] placed in
                guard ahead, let self else { return }
                StagePictures.prefetch(pictureURLs(pictures(s.assetIDs())).filter { placed.contains($0.lastPathComponent) })
            }
        }
        t.measure("media") {
            if media.folder != presenting.folder || media.files != presenting.files {
                media = StageMediaFiles(folder: presenting.folder, files: presenting.files)
            }
        }
        // This step's picture and the next ones' are kept in the cache as one set; this step's is decoded ahead now
        // (the stage's hitches at Next came from decoding as the slide came on).
        if ahead {
            t.measure("prefetch") {
                StagePictures.keep(pictureURLs(pictures(s.assetIDs())))
                StagePictures.prefetch(pictureURLs(pictures(s.assetIDs(ahead: 0))))
            }
        }
        missingMedia = presenting.missing
        // What the speaker can't see while looking at the audience, from any source: said to VoiceOver.
        let spoken = PresenterSpeech.changes(from: session, to: s)
        // The stage's frame goes to the pacer in the same transaction, so its entrance animates as the session's change.
        if let animation { withAnimation(animation) { session = s; offerStage() } } else { session = s; offerStage() }
        if !spoken.isEmpty {
            if collectedSpeech != nil { collectedSpeech?.append(Self.words(spoken)) } else { Announce.say(Self.words(spoken)) }
        }
    }

    /// The stage's frame now, to the pacer (which shows it at once or within a third of a second, and tells the player).
    private func offerStage() {
        guard let s = session else { return }
        paced.offer(StageFrame(stage: s.stage, transition: transition, poll: PollController.shared.stage))
    }

    /// A new talk on the stage: the pacer starts empty and tells the film player what it shows; a poll's plate changing
    /// is offered too (once watched, for the app's life).
    private func beginPacing() {
        if awake == nil {
            awake = ProcessInfo.processInfo.beginActivity(options: [.idleDisplaySleepDisabled, .userInitiated], reason: L10n.t("presenter.keepAwakeReason"))
        }
        paced.reset()
        paced.onShow = { PresentationController.shared.stageShows($0) }
        if !pollWatched { pollWatched = true; watchPollForStage() }
    }

    private func watchPollForStage() {
        withObservationTracking { _ = PollController.shared.stage } onChange: {
            Task { @MainActor in
                PresentationController.shared.offerStage()
                PresentationController.shared.watchPollForStage()
            }
        }
    }

    /// While an agent's command runs, what show() would say is gathered here and said once with who asked: two
    /// announcements in a row cut each other off (found 2026-12-01: "Requested by an agent" cut off the step).
    @ObservationIgnored var collectedSpeech: [String]?

    /// Several things to say as one announcement, each ending as a sentence.
    static func sentences(_ parts: [String]) -> String {
        let parts = parts.filter { !$0.isEmpty }
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.map { p in ".?!…".contains(p.last!) ? p : p + "." }.joined(separator: " ")
    }

    /// The words for what the speaker hears (PresenterSpeech), said as one announcement so one doesn't cut off another.
    static func words(_ spoken: [PresenterSpoken]) -> String {
        sentences(spoken.map { s -> String in
            switch s {
            case .step(let n, let count, let title):
                title.isEmpty ? L10n.f("presenter.step", n, count) : L10n.f("presenter.sayStep", n, count, title)
            case .librarySlide(let title): L10n.f("presenter.sayLibrarySlide", title)
            case .held(let on): L10n.t(on ? "presenter.held" : "presenter.notHeld")
            case .blackout(let on): L10n.t(on ? "presenter.black" : "presenter.notBlack")
            case .timer(let running): L10n.t(running ? "presenter.sayTimerStarted" : "presenter.sayTimerStopped")
            case .twoMinutesLeft: L10n.t("presenter.sayTwoMinutesLeft")
            case .timeUp: L10n.t("presenter.sayTimeUp")
            case .insight(let line): L10n.f("presenter.sayInsight", InsightWords.plain(line))
            }
        })
    }

    /// The presenting folder's files for these assets.
    private func pictureURLs(_ ids: [String]) -> [URL] {
        ids.compactMap { presenting.files[$0].map { presenting.folder.appending(path: $0) } }
    }

    // MARK: Commands

    /// Runs a command from the presenter's keys, buttons, the phone (later) or an agent. Returns false for a duplicate.
    @discardableResult
    func command(_ c: SessionCommand, id: String? = nil) throws(SessionError) -> Bool {
        guard var s = session else { throw SessionError("not_presenting", L10n.t("reason.notPresenting")) }
        let before = s.state.step
        let ran = try s.apply(c, id: id)
        guard ran else { return false }
        let moved = s.state.step != before
        if moved { transition = s.transition(from: before, to: s.state.step) }
        let effect = transition
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || s.state.calmMotion == true
        show(s, animation: moved && !calm ? .easeInOut(duration: StageView.duration(effect)) : nil)
        afterChange()
        return true
    }

    /// A terminal intro moves on by itself when it has typed, thought and held (presenter-2 `terminalShouldAdvance`).
    @ObservationIgnored private var terminalWatch: Task<Void, Never>?
    /// The timer's value at the watch's last look, for the planned time's cues.
    @ObservationIgnored private var timerSaid: Double?
    /// The terminal intro's key clicks (PLAN §2.4), and how far it had typed at the watch's last look on which visit.
    @ObservationIgnored private let terminalSound = TerminalSound()
    var terminalClicks: Int { terminalSound.clicks }
    @ObservationIgnored private var typedSeen: (visit: String, typed: Int)?
    private func watchTerminal() {
        terminalWatch?.cancel()
        timerSaid = nil
        terminalWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, let s = self.session else { continue }
                if s.terminalShouldAdvance(at: Date()) { _ = try? self.command(.next, id: "terminal-\(s.state.epoch)-\(s.state.step)") }
                self.clickTerminal(s)
                // The planned time's cues, said as the timer passes them (two minutes left, the time up).
                let t = s.state.timer(at: Date())
                if let before = self.timerSaid, s.state.runningSince != nil {
                    let cues = PresenterSpeech.timeCues(from: before, to: t, plannedMinutes: s.talk.settings.duration)
                    if !cues.isEmpty { Announce.say(Self.words(cues)) }
                }
                self.timerSaid = t
            }
        }
    }

    /// A quiet click as the terminal intro types (presenter-2: for each frame that adds a letter that isn't a space), up
    /// to two a look 50 ms apart, as the letters come. Not while held or black, nor with Reduce Motion or Calm Motion
    /// (presenter-2's `reduced`), and only while this visit's typing goes on.
    private func clickTerminal(_ s: Session) {
        guard case .terminal(let prompt, let thinking, _)? = s.currentContent?.media, let started = s.state.terminalStartedAt,
              !s.state.held, !s.state.blackout, s.state.calmMotion != true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        else { typedSeen = nil; return }
        let typed = Terminal.frame(prompt, elapsed: Date().timeIntervalSince(started), thinking: thinking).typed
        let visit = "\(s.state.epoch)-\(s.state.step)"
        defer { typedSeen = (visit, typed) }
        guard let seen = typedSeen, seen.visit == visit, typed > seen.typed else { return }
        let text = Array(Terminal.formatted(prompt).text)
        let added = text[min(seen.typed, text.count)..<min(typed, text.count)]
        let letters = added.filter { !$0.isWhitespace }.count
        guard letters > 0 else { return }
        terminalSound.click()
        if letters > 1 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.terminalSound.click() }
        }
    }

    /// The window's own commands never fail in a way worth more than a beep. What they change is said in show().
    func tap(_ c: SessionCommand) {
        // The presenter acted: "Requested by" in the top bar was about the last move made by someone else (2026-12-02:
        // it stayed after the presenter's own Start Over).
        do { if try command(c) { lastRequest = nil } } catch { NSSound.beep(); Announce.say(error.message) }
    }

    // MARK: Voice

    /// A session changed by voice (a transcript added): no animation, journal written.
    func update(_ s: Session) {
        show(s)
        afterChange()
    }

    func setAnalyzing(_ on: Bool, error: String? = nil) {
        guard var s = session else { return }
        s.setAnalyzing(on, error: error)
        show(s)
    }

    func setSlideSearch(_ query: String?) {
        guard var s = session else { return }
        s.setSlideSearch(query)
        show(s)
    }

    /// An analysis made for `epoch`; dropped by the session when the picture has changed since.
    func applyAnalysis(_ a: Analysis, epoch: Int, utterance: String) {
        guard var s = session else { return }
        let had = s.state.insight
        let hadSuggestion = s.state.suggestion != nil
        guard s.applyAnalysis(a, epoch: epoch, utterance: utterance) else { return }
        if !hadSuggestion, s.state.suggestion != nil { Announce.say(L10n.t("voice.suggestion")) }
        show(s, animation: s.state.insight != had && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeInOut(duration: 0.6) : nil)
        afterChange()
    }

    /// A library slide asked for by voice, shown on top of the talk (presenter-2 `openDetour`). Its media is written for
    /// the stage first, so it shows like any slide.
    func openDetour(_ found: LibrarySlide, query: String) {
        guard var s = session else { return }
        let store = LibraryController.shared.store
        presenting.addDetour(found.assets, sources: [store.mediaFolder]) { store.data($0) }
        do { try s.openDetour(SlideRequest.detour(found, query: query, language: s.talk.settings.language)) } catch { return }
        transition = .dissolve
        show(s, animation: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeInOut(duration: StageView.duration(.dissolve)))
        afterChange()
    }

    private func afterChange() {
        guard let s = session else { return }
        // The film player follows the paced stage (stageShows), not the session: sound never before its picture.
        let t = StepTimings.shared
        t.measure("journal") { try? journal.write(JournalEntry(documentName: documentName, talk: s.talk, state: s.state)) }
        // A terminal step starts typing when it is on the stage (not under black), once per visit.
        if case .terminal? = s.currentContent?.media, s.state.terminalStartedAt == nil, !s.state.blackout {
            DispatchQueue.main.async { _ = try? self.command(.terminalStart) }
        }
        guard Self.phoneOn else { return }
        t.measure("poll") { PollController.shared.select(s) }
        t.measure("sms") { SMSController.shared.sync(s) }
        t.measure("phone") { PhoneController.shared.update() }
    }

    /// Connect Phone…: a sheet on the presenter window with the QR code.
    func showPhone() {
        guard let window = presenterWindow, window.attachedSheet == nil else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        sheet.followsSystemAppearance()
        sheet.contentViewController = hostingController(PhoneView { [weak window, weak sheet] in
            if let sheet { window?.endSheet(sheet) }
        }, .system)
        window.makeKeyAndOrderFront(nil)
        window.beginSheet(sheet)
    }

    // MARK: Windows

    private func openWindows(on screen: NSScreen?) {
        player.onEnd = { [weak self] url in self?.filmEnded(url) }
        StepTimings.shared.measure("present.windows") { makeWindows(on: screen) }
    }

    /// A film played to its end on the stage: a slide set to Next When the Film Ends moves on (presenter-2's intro film),
    /// once per step (the id carries the epoch, so a film ending again after Back doesn't count twice for one visit).
    private func filmEnded(_ url: URL) {
        guard let s = session, case .video(let asset, _, _)? = s.currentContent?.media, media.url(asset) == url,
              s.movesOn(whenFilmEnds: asset) else { return }
        _ = try? command(.next, id: "film-end-\(s.state.epoch)-\(s.state.step)")
    }

    private func makeWindows(on screen: NSScreen?) {
        // Pictures are decoded at the stage screen's size and into its color space (the main screen when rehearsing in a
        // window), and again for another screen if the stage moves (watchStageScreen).
        if let target = screen ?? NSScreen.main { StagePictures.follow(target) }
        let w: NSWindow
        if let screen {
            // A screen of its own: borderless, over its menu bar, the pointer hidden.
            w = StageWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false, screen: screen)
            w.title = L10n.f("stage.windowTitle", documentName)   // not drawn; what VoiceOver calls it
            w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.setFrame(screen.frame, display: true)
            stageDisplay = Self.displayNumber(screen)
            lostDisplay = nil
            screensWatch.map { NotificationCenter.default.removeObserver($0) }
            screensWatch = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { PresentationController.shared.screensChanged() }
            }
        } else {
            // One screen: the stage in a window beside the presenter's, for rehearsing.
            w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540), styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
            w.title = L10n.f("stage.windowTitle", documentName)
            w.contentAspectRatio = NSSize(width: 16, height: 9)
            w.contentMinSize = StageWindowView.minimumSize
            w.center()
        }
        // The stage has no size of its own (it fills what it gets); the window decides, never the content.
        // (present.windows.* split the step for PERFORMANCE-NOTES' open item, the first frame at Present.)
        StepTimings.shared.measure("present.windows.stageHost") { w.host(StageWindowView(), .stage) }
        w.isReleasedWhenClosed = false
        w.backgroundColor = .black
        StepTimings.shared.measure("present.windows.stageShow") { w.orderFront(nil) }
        stageWindow = w
        watchStageScreen(w)

        installKeys()
        guard Self.presenterOn else { return }
        // The presenter window comes just after the stage's first frame is committed. Built in the same turn, it held
        // the stage's first frame back by 60–140 ms (side by side 2026-12-01: the stage appeared 95–184 ms after
        // Present with it, 38–47 ms without; PERFORMANCE-NOTES, the first frame at Present). Only for this
        // presentation: a Stop or a new Present in between leaves it alone.
        #if DEBUG
        if Self.DrommerTestPresenterSameTurn { StepTimings.shared.measure("present.presenterWindow") { makePresenterWindow(stageScreen: screen) }; return }
        #endif
        afterNextCommit { [weak self, weak w] in
            guard let self, self.isPresenting, let w, w === self.stageWindow, self.presenterWindow == nil else { return }
            StepTimings.shared.measure("present.presenterWindow") { self.makePresenterWindow(stageScreen: screen) }
        }
    }

    static func displayNumber(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    /// The Mac's screens changed during a talk (StageScreens): the stage's own screen gone, it steps aside into a small
    /// window behind the presenter's, so the speaker keeps the presenter window; that screen back, it fills it again.
    private func screensChanged() {
        guard isPresenting, let w = stageWindow else { return }
        let screens = NSScreen.screens
        switch StageScreens.change(filling: stageDisplay, waitingFor: lostDisplay, screens: screens.compactMap(Self.displayNumber)) {
        case .none: return
        case .lost:
            lostDisplay = stageDisplay
            stageDisplay = nil
            w.level = .normal
            w.collectionBehavior = []
            let area = (presenterWindow?.screen ?? NSScreen.main ?? screens.first)?.visibleFrame ?? .zero
            w.setFrame(NSRect(x: area.minX + 24, y: area.minY + 24, width: 480, height: 270), display: true)
            if let p = presenterWindow { w.order(.below, relativeTo: p.windowNumber); p.makeKeyAndOrderFront(nil) }
            lastRequest = L10n.t("presenter.stageScreenGone")
            Announce.say(L10n.t("presenter.stageScreenGone"))
        case .back:
            guard let screen = screens.first(where: { Self.displayNumber($0) == lostDisplay }) else { return }
            stageDisplay = lostDisplay
            lostDisplay = nil
            w.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            w.setFrame(screen.frame, display: true)
            w.orderFront(nil)
            StagePictures.follow(screen)
            lastRequest = L10n.t("presenter.stageScreenBack")
            Announce.say(L10n.t("presenter.stageScreenBack"))
        }
    }

    /// Runs `body` on the main queue once the current turn's Core Animation commit is done (a one-shot observer ordered
    /// just after Core Animation's own, 2 000 000, as timeFirstCommit).
    private func afterNextCommit(_ body: @escaping @MainActor () -> Void) {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 2_000_001) { _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { body() } }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    private func makePresenterWindow(stageScreen screen: NSScreen?) {
        let p = StepTimings.shared.measure("present.windows.presenterWindow") {
            NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800), styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                     backing: .buffered, defer: false)
        }
        // The talk window's shape: no title band, the title small at the top left beside the window buttons, the top bar
        // right under them (SwiftUI's safe area keeps it out of the band, so its presses aren't eaten).
        p.titlebarAppearsTransparent = true
        p.toolbarStyle = .unifiedCompact
        p.toolbar = NSToolbar(identifier: "Presenter")
        p.title = L10n.f("presenter.windowTitle", documentName)
        p.darkChrome()   // the presenter follows the theme; the stage keeps the talk's own design
        StepTimings.shared.measure("present.windows.presenterHost") { p.host(PresenterView(), .dark) }
        p.isReleasedWhenClosed = false
        StepTimings.shared.measure("present.windows.presenterFrame") {
            p.restoreFrame("PresenterWindow", minimum: NSSize(width: 900, height: 600), otherwise: NSSize(width: 1100, height: 720))
        }
        if p.frame.origin == .zero { p.center() }
        // Never under the stage: a presenter window remembered on the screen the stage now fills moves to another
        // screen (Anders 2026-11-28: it opened beneath the stage on his ultrawide, out of reach).
        if let stageScreen = screen, p.frame.intersects(stageScreen.frame),
           let other = NSScreen.screens.first(where: { $0 != stageScreen }) {
            let area = other.visibleFrame
            let size = NSSize(width: min(p.frame.width, area.width), height: min(p.frame.height, area.height))
            p.setFrame(NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), display: false)
        }
        p.delegate = PresenterWindowDelegate.shared
        StepTimings.shared.measure("present.windows.presenterShow") { p.makeKeyAndOrderFront(nil) }
        presenterWindow = p
    }

    /// The presenter's keys, in the presenter window and on the stage (presenter-2: arrows and space move, H holds,
    /// B blacks out, K plays or pauses the film, T the timer). A clicker sends Page Down/Up or the arrows.
    private func installKeys() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let handled = MainActor.assumeIsolated { () -> Bool in
                let c = PresentationController.shared
                guard c.isPresenting, let key = event.window, key === c.presenterWindow || key === c.stageWindow,
                      event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
                // A focused control keeps the key it needs (PresenterKeys): text fields every key, a button Space, a
                // segmented control or slider the arrows; a clicker's Page Down/Up always moves the talk.
                let focus: PresenterKeys.Focus = switch key.firstResponder {
                case let t as NSTextView where t.isEditable: .text
                case is NSTextField: .text
                case is NSSegmentedControl, is NSSlider, is NSStepper: .adjustable
                case is NSButton, is NSPopUpButton, is NSSwitch: .button
                default: .none
                }
                let glitching = c.session?.state.glitchStartedAt.map { Date().timeIntervalSince($0) < Glitch.duration } ?? false
                if PresenterKeys.stopsGlitch(keyCode: event.keyCode, focus: focus, glitchRunning: glitching) { c.tap(.glitchStop); return true }
                if PresenterKeys.endsPresenting(keyCode: event.keyCode, focus: focus) { c.stop(); return true }
                let command = PresenterKeys.command(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers, focus: focus)
                guard let command else { return false }
                // A held key moves once (F1): its repeats are taken and dropped.
                if event.isARepeat, PresenterKeys.ignoresRepeat(command) { return true }
                c.tap(command)
                return true
            }
            return handled ? nil : event
        }
    }

    /// The stage window shows a frame (paced, F1): the one film player follows it, so a film starts when its picture
    /// is on the stage, and a film step skipped while a change waited never sounds.
    func stageShows(_ frame: StageFrame) {
        let cue = frame.film
        lastFilmCue = cue
        StepTimings.shared.measure("player") { player.sync(url: cue.flatMap { media.url($0.asset) }, playing: cue?.playing ?? false) }
    }

    // MARK: For agents

    var info: PresentationInfo? {
        guard let s = session else { return nil }
        let next: String? = s.steps.indices.contains(s.state.step + 1) ? s.talk.content(of: s.steps[s.state.step + 1].subslide ?? s.steps[s.state.step + 1].slide)?.title : nil
        var info = PresentationInfo(documentName: documentName, step: s.state.step, count: s.steps.count, held: s.state.held, blackout: s.state.blackout,
                                    timer: s.state.timer(at: Date()), current: s.currentContent?.title ?? "", next: next, videoWaiting: s.videoWaiting,
                                    videoPlaying: s.videoPlaying, allowAgentControl: allowAgentControl, epoch: s.state.epoch, version: s.state.version)
        info.audience.phones = PhoneController.shared.status.phones
        info.audience.sms = SMSController.shared.view.status.rawValue
        info.audience.glitch = s.state.glitchStartedAt.map { Date().timeIntervalSince($0) < Glitch.duration } ?? false
        if let r = PollController.shared.current {
            info.audience.poll = .init(code: PollController.shared.status.code, open: r.open, revealed: r.revealed, total: r.total)
        }
        return info
    }
}

/// The stage's borderless window: it may take keys (so the clicker works with the stage in front) but never the menu bar.
final class StageWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Closing the presenter window asks nothing: it stops presenting (the stage closes with it).
@MainActor
final class PresenterWindowDelegate: NSObject, NSWindowDelegate {
    static let shared = PresenterWindowDelegate()
    func windowWillClose(_ notification: Notification) {
        let c = PresentationController.shared
        if c.isPresenting, !c.quitting { c.stop() }
    }
}

/// What the stage window shows: the session's stage projection, nothing else, paced so the audience never sees more
/// than three changes a second (PacedStage, F1); the presenter window shows every press unpaced.
struct StageWindowView: View {
    @State private var controller = PresentationController.shared

    var body: some View {
        if let s = controller.session {
            // What the controller's pacer has shown (it is offered every change by the controller, not by this view).
            let f = controller.paced.shown ?? StageFrame(stage: s.stage, transition: controller.transition, poll: PollController.shared.stage)
            StageView(stage: f.stage, transition: f.transition, media: controller.media, player: controller.player,
                      poll: f.poll, sms: SMSController.shared.stage)
                .environment(\.stageWords, .app)
                .ignoresSafeArea()
                .onHover { inside in if inside { NSCursor.setHiddenUntilMouseMoves(true) } }
                .onAppear { controller.windowAppeared("present.stageAppeared") }
        } else {
            Color.black
        }
    }
}

extension StageWindowView {
    static let minimumSize = NSSize(width: 480, height: 270)
}

extension StageWords {
    /// The stage's few words, in the app's language.
    static var app: StageWords {
        StageWords(thinking: L10n.t("stage.thinking"), language: Locale.current.identifier) { L10n.count("stage.votes", $0) }
    }
}
