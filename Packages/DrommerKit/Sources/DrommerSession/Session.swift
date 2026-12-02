import DrommerCore
import Foundation

/// One step of a presented talk: a main slide, or one of its subslides.
public struct StepRef: Codable, Equatable, Hashable, Sendable {
    public var slide: UUID
    public var subslide: UUID?

    public init(slide: UUID, subslide: UUID? = nil) {
        self.slide = slide
        self.subslide = subslide
    }

    /// The steps of a talk in presenting order. A disabled slide is skipped with its subslides.
    public static func steps(of talk: Talk) -> [StepRef] {
        talk.slides.filter(\.content.enabled).flatMap { slide in
            [StepRef(slide: slide.id)] + slide.subslides.filter(\.content.enabled).map { StepRef(slide: slide.id, subslide: $0.id) }
        }
    }
}

/// What the live session knows (a port of presenter-2 `server/session.ts`, without the voice parts yet).
///
/// `epoch` goes up whenever what is shown changes or the presenter intervenes, so a late answer (a voice
/// suggestion, a phone tap) made for an older epoch is dropped. `version` goes up on every change.
public struct SessionState: Codable, Equatable, Sendable {
    public var id: UUID
    public var talkID: UUID
    public var step: Int
    public var epoch: Int
    public var version: Int
    public var held: Bool
    public var blackout: Bool
    public var runningSince: Date?
    /// Seconds the timer ran before `runningSince`.
    public var elapsed: Double
    /// The timer is shown on the stage for the audience too (presenter-2 `timerPublic`). Nil in a journal from before
    /// 2026-12-02: not shown.
    public var timerOnStage: Bool?
    /// Calm Motion (presenter-2 `motion: false`): the stage moves as with Reduce Motion for the rest of the talk,
    /// whatever the Mac's setting. Nil in a journal from before 2026-12-02: off.
    public var calmMotion: Bool?
    /// The live insight on the stage (empty: none).
    public var insight: String
    /// How the insight relates to what was said; nil in a journal from before 2026-12-01 (read as `.insight`).
    public var insightKind: InsightKind?
    /// The insights shown on this step, newest last (at most `shownInsightsKept`): the analysis is told not to repeat
    /// or resemble them, and one that does anyway is dropped (aipresenterv5's per-slide history). Nil: none yet.
    public var shownInsights: [String]?
    /// A film without autoplay has been started on this step (the first Next starts it, presenter-2 `videoWaiting`).
    public var videoStarted: Bool
    public var videoPaused: Bool
    /// Ids of the latest commands, so the same command sent twice (a phone retrying) moves only once.
    public var recentCommands: [String]

    // Voice (phase 3). All private: none of it reaches the stage except `insight` and a requested library slide.
    public var mode: NavigationMode
    /// A suggested move to the next step, for the presenter to confirm (assisted mode); never applied by itself.
    public var suggestion: Suggestion?
    public var coach: String
    public var question: String
    public var answer: String
    public var transcripts: [Transcript]
    public var analyzing: Bool
    public var aiError: String?
    /// A library slide shown at the speaker's explicit request, on top of the talk; the talk stays at `step`.
    public var detour: Detour?
    /// A spoken request being looked up in the library.
    public var slideSearch: String?
    /// The easter egg running since then (presenter-2 `glitchStartedAt`); a new picture or a film ends it.
    public var glitchStartedAt: Date?
    /// When the current terminal step began typing (presenter-2 `openingStartedAt`); nil on other steps.
    public var terminalStartedAt: Date?

    public init(talkID: UUID) {
        id = UUID()
        self.talkID = talkID
        step = 0
        epoch = 0
        version = 0
        held = false
        blackout = false
        runningSince = nil
        elapsed = 0
        timerOnStage = nil
        calmMotion = nil
        insight = ""
        insightKind = nil
        shownInsights = nil
        videoStarted = false
        videoPaused = false
        recentCommands = []
        mode = .assisted
        suggestion = nil
        coach = ""
        question = ""
        answer = ""
        transcripts = []
        analyzing = false
        aiError = nil
        detour = nil
        slideSearch = nil
    }

    public static let keptTranscripts = 50

    public static let shownInsightsKept = 8

    public static let rememberedCommands = 64

    public func timer(at now: Date) -> Double {
        elapsed + (runningSince.map { now.timeIntervalSince($0) } ?? 0)
    }
}

public enum SessionCommand: Equatable, Sendable {
    case next, prev
    case goto(Int)
    /// Toggles hold: the picture stays and voice suggestions pause.
    case hold
    /// Toggles a black stage.
    case blackout
    /// Starts or stops the timer.
    case timer
    /// Shows the timer on the stage, or takes it away (the presenter's choice; not in the API).
    case timerOnStage(Bool)
    /// Calm Motion on or off (the presenter's choice; not in the API).
    case calmMotion(Bool)
    /// Starts a rehearsal over without leaving presenting (presenter-2 `reset`): the first step, the timer from 0:00
    /// and running, and nothing said, suggested, held or blacked out; the presenter's choices for the stage (Timer on
    /// Stage, Calm Motion) and the navigation mode stay. The presenter's own; not in the API.
    case startOver
    case clearInsight
    /// Plays or pauses the current slide's film; a film waiting for its start begins.
    case video
    /// Takes the voice suggestion (only the one made for this epoch, to the next step).
    case confirm
    /// Drops the suggestion and a library search in flight.
    case dismiss
    case mode(NavigationMode)
    /// The easter egg (key 1, or the phone): starts once; another press while it runs does nothing.
    case glitch
    case glitchStop
    /// The stage is showing a terminal step: it starts typing now (once per visit).
    case terminalStart
}

/// The easter egg's timing, shared by the stage and the presenter (presenter-2 `shared/glitch.ts`).
public enum Glitch {
    public static let orbAt: TimeInterval = 13
    public static let recoveryAt: TimeInterval = orbAt + 37.8
    public static let duration: TimeInterval = recoveryAt + 6

    public enum Phase: String, Sendable { case subtle, code, corrupt, surge, orb, recovery, done }

    public static func phase(_ elapsed: TimeInterval) -> Phase {
        switch max(0, elapsed) {
        case duration...: .done
        case recoveryAt...: .recovery
        case orbAt...: .orb
        case 10...: .surge
        case 6...: .corrupt
        case 3...: .code
        default: .subtle
        }
    }

    /// Safe for photosensitive viewers (WCAG 2.3.1: at most three flashes in any second), shown to an audience that
    /// can't turn it off: the torn bands change at most three times a second, and the white flash comes at most once a
    /// second, only in the surge, for a sixth of a second.
    public static let changesPerSecond = 3.0

    /// Which picture of the bands to draw: changes `changesPerSecond` times a second.
    public static func tick(_ elapsed: TimeInterval) -> Int { Int(max(0, elapsed) * changesPerSecond) }

    /// Whether the white flash is on.
    public static func flash(_ elapsed: TimeInterval) -> Bool {
        phase(elapsed) == .surge && elapsed.truncatingRemainder(dividingBy: 1) < 1.0 / 6
    }
}

public enum NavigationMode: String, Codable, Sendable, CaseIterable {
    /// Voice gives insights and support; moving is by hand.
    case manual
    /// Voice may suggest the next step; the presenter confirms with one press.
    case assisted
}

public struct Suggestion: Codable, Equatable, Sendable {
    public var target: Int
    public var reason: String
    public var epoch: Int
    public var utterance: String
}

/// A library slide on the stage at the speaker's request (presenter-2 `Detour`).
public struct Detour: Codable, Equatable, Sendable {
    public var librarySlide: UUID
    public var title: String
    public var query: String
    public var steps: [SlideContent]
    public var index: Int

    public init(librarySlide: UUID, title: String, query: String, steps: [SlideContent]) {
        self.librarySlide = librarySlide
        self.title = title
        self.query = query
        self.steps = steps
        index = 0
    }
}

public struct Transcript: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable { case live, rehearsal, text }
    public var id: String
    public var text: String
    public var source: Source
    public var at: Date
    public var step: Int

    public init(id: String = UUID().uuidString, text: String, source: Source, at: Date = Date(), step: Int) {
        self.id = id
        self.text = text
        self.source = source
        self.at = at
        self.step = step
    }
}

/// How a live insight relates to what the speaker said (aipresenterv5's `kind`); the stage draws each its own way.
public enum InsightKind: String, Codable, Sendable, CaseIterable {
    /// The speaker's own words, verbatim (checked against what was said: otherwise it is shown as a statement).
    case quote
    /// The point, reworded.
    case statement
    /// The point, distilled hard.
    case insight
}

/// Comparing insights and speech as words: case, **emphasis**, punctuation and spacing aside.
public enum InsightText {
    public static func normalised(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The same insight again, as words.
    public static func same(_ a: String, _ b: String) -> Bool {
        let x = normalised(a)
        return !x.isEmpty && x == normalised(b)
    }

    /// The insight's words stand, in that order, in what was said.
    public static func isVerbatim(_ insight: String, in said: [String]) -> Bool {
        let words = normalised(insight)
        guard !words.isEmpty else { return false }
        return said.contains { " \(normalised($0)) ".contains(" \(words) ") } || " \(normalised(said.joined(separator: " "))) ".contains(" \(words) ")
    }
}

/// What the live analysis made of an utterance (presenter-2 `Analysis`). Built by DrommerAI after its filters.
public struct Analysis: Equatable, Sendable {
    public var advance: Bool
    public var reason: String
    public var insight: String
    public var insightKind: InsightKind
    public var coach: String
    public var question: String
    public var answer: String
    /// An explicit request to show a library slide, in the speaker's words.
    public var slideRequest: String?

    public init(advance: Bool, reason: String = "", insight: String = "", coach: String = "", question: String = "", answer: String = "",
                slideRequest: String? = nil, insightKind: InsightKind = .insight) {
        self.advance = advance
        self.reason = reason
        self.insight = insight
        self.insightKind = insightKind
        self.coach = coach
        self.question = question
        self.answer = answer
        self.slideRequest = slideRequest
    }
}

public struct SessionError: Error, Equatable, Sendable, CustomStringConvertible {
    public var code: String
    public var message: String
    public init(_ code: String, _ message: String) {
        self.code = code
        self.message = message
    }
    public var description: String { message }
}

/// A talk being presented: the frozen talk (editing in the Studio never reaches it), its steps and the state.
public struct Session: Equatable, Sendable {
    public private(set) var talk: Talk
    public private(set) var steps: [StepRef]
    public var state: SessionState

    /// `timerFrom`: the timer runs from then (the presenter's start, as presenter-2 starts it with the talk); nil
    /// leaves it stopped.
    public init(presenting talk: Talk, timerFrom: Date? = nil) {
        self.talk = talk
        steps = StepRef.steps(of: talk)
        state = SessionState(talkID: talk.id)
        state.runningSince = timerFrom
    }

    /// Picks up a journal after a crash or a restart. The epoch moves on, so commands and suggestions made
    /// before the restart stay invalid; the timer is stopped until the presenter starts it again.
    public init(resuming entry: JournalEntry, at now: Date = Date()) {
        talk = entry.talk
        steps = StepRef.steps(of: entry.talk)
        state = entry.state
        state.elapsed = state.timer(at: now)
        state.runningSince = nil
        state.step = min(max(0, state.step), max(0, steps.count - 1))
        state.epoch += 1
        state.version += 1
        // A film doesn't start by itself after a restart: it waits for the presenter (presenter-2 IMPROVEMENTS §1).
        if case .video = currentContent?.media { state.videoPaused = true }
    }

    public var current: StepRef? { steps.indices.contains(state.step) ? steps[state.step] : nil }

    /// A film ended on the stage: true when that is this step's film and the slide moves on by itself (presenter-2's
    /// intro film, `opening`). Not while held or black, during a library slide or the easter egg, nor on the last step.
    public func movesOn(whenFilmEnds asset: String) -> Bool {
        guard let c = currentContent, c.nextWhenFilmEnds, case .video(let a, _, _)? = c.media, a == asset else { return false }
        return !state.held && !state.blackout && state.detour == nil && state.glitchStartedAt == nil && state.step < steps.count - 1
    }

    /// Applies a command. Returns false when a command with the same id was already applied (nothing changes).
    @discardableResult
    public mutating func apply(_ command: SessionCommand, id: String? = nil, at now: Date = Date()) throws(SessionError) -> Bool {
        if let id {
            guard !state.recentCommands.contains(id) else { return false }
        }
        switch command {
        case .next:
            if videoWaiting { startVideo() }
            else if var d = state.detour {
                // Next walks through the library slide's subslides, then returns to the same step of the talk.
                if d.index < d.steps.count - 1 { d.index += 1; state.detour = d; showDetourStep() } else { closeDetour() }
            } else if state.step < steps.count - 1 { show(state.step + 1) }
        case .prev:
            if state.detour != nil { closeDetour() } else if state.step > 0 { show(state.step - 1) }
        case .goto(let target):
            guard steps.indices.contains(target) else {
                throw SessionError("no_such_step", "There is no step \(target); the talk has \(steps.count) (0–\(max(0, steps.count - 1))).")
            }
            show(target)
        case .hold:
            state.held.toggle()
            state.epoch += 1
            state.suggestion = nil
            state.analyzing = false
            state.slideSearch = nil
        case .blackout:
            state.blackout.toggle()
        case .timer:
            if let since = state.runningSince {
                state.elapsed += now.timeIntervalSince(since)
                state.runningSince = nil
            } else {
                state.runningSince = now
            }
        case .timerOnStage(let on):
            state.timerOnStage = on
        case .calmMotion(let on):
            state.calmMotion = on
        case .startOver:
            var fresh = SessionState(talkID: talk.id)
            fresh.id = state.id
            fresh.version = state.version
            fresh.epoch = state.epoch + 1
            fresh.recentCommands = state.recentCommands
            fresh.mode = state.mode
            fresh.timerOnStage = state.timerOnStage
            fresh.calmMotion = state.calmMotion
            fresh.runningSince = now
            state = fresh
        case .clearInsight:
            state.insight = ""
        case .video:
            guard case .video = currentContent?.media else { throw SessionError("no_film", "This slide has no film.") }
            if videoWaiting { startVideo() } else { state.videoPaused.toggle() }
        case .confirm:
            if let sg = state.suggestion, !state.held, sg.epoch == state.epoch, sg.target == state.step + 1, state.detour == nil {
                show(sg.target)
            }
        case .dismiss:
            state.suggestion = nil
            state.slideSearch = nil
            state.epoch += 1
            state.analyzing = false
        case .glitch:
            if state.glitchStartedAt.map({ now.timeIntervalSince($0) >= Glitch.duration }) ?? true {
                state.glitchStartedAt = now
                state.suggestion = nil
                state.epoch += 1
                state.analyzing = false
            }
        case .glitchStop:
            state.glitchStartedAt = nil
        case .terminalStart:
            guard case .terminal? = currentContent?.media, state.terminalStartedAt == nil else { return false }
            state.terminalStartedAt = now
        case .mode(let m):
            state.mode = m
            state.suggestion = nil
            state.epoch += 1
            state.analyzing = false
        }
        if let id {
            state.recentCommands.append(id)
            if state.recentCommands.count > SessionState.rememberedCommands { state.recentCommands.removeFirst() }
        }
        state.version += 1
        return true
    }

    private mutating func show(_ step: Int) {
        state.step = step
        state.detour = nil
        state.glitchStartedAt = nil
        state.terminalStartedAt = nil
        resetForNewPicture()
    }

    /// Whatever was said, suggested or searched for the old picture no longer applies (presenter-2 `showSlide`).
    private mutating func resetForNewPicture() {
        state.epoch += 1
        state.insight = ""
        state.insightKind = nil
        state.shownInsights = nil
        state.videoStarted = false
        state.videoPaused = false
        state.suggestion = nil
        state.coach = ""
        state.question = ""
        state.answer = ""
        state.analyzing = false
        state.aiError = nil
        state.slideSearch = nil
    }

    private mutating func showDetourStep() { resetForNewPicture() }

    private mutating func closeDetour() {
        state.detour = nil
        resetForNewPicture()
    }

    /// Shows a library slide on top of the talk (a spoken, explicit request). The talk stays where it is.
    public mutating func openDetour(_ detour: Detour) throws(SessionError) {
        guard !detour.steps.isEmpty else { throw SessionError("empty_slide", "The library slide has nothing to show.") }
        state.detour = detour
        resetForNewPicture()
        state.version += 1
    }

    /// Records a finished utterance (kept for context, never shown on the stage).
    public mutating func addTranscript(_ t: Transcript) {
        state.transcripts.append(t)
        if state.transcripts.count > SessionState.keptTranscripts { state.transcripts.removeFirst(state.transcripts.count - SessionState.keptTranscripts) }
        state.version += 1
    }

    /// Applies an analysis made for `epoch`. Returns false when the picture has changed since (a late answer is dropped).
    @discardableResult
    public mutating func applyAnalysis(_ a: Analysis, epoch: Int, utterance: String) -> Bool {
        guard state.epoch == epoch else { return false }
        state.analyzing = false
        if a.advance, !state.held, state.detour == nil, state.mode == .assisted, state.step < steps.count - 1 {
            state.suggestion = Suggestion(target: state.step + 1, reason: a.reason, epoch: epoch, utterance: utterance)
        } else {
            state.suggestion = nil
        }
        let shown = [state.insight] + (state.shownInsights ?? [])
        if !a.insight.isEmpty, !shown.contains(where: { InsightText.same($0, a.insight) }) {
            state.insight = a.insight
            // A quote is shown as the speaker's own words, so it must be them: else a statement, whatever was claimed.
            let said = state.transcripts.filter { $0.step == state.step }.map(\.text) + [utterance]
            state.insightKind = a.insightKind == .quote && !InsightText.isVerbatim(a.insight, in: said) ? .statement : a.insightKind
            state.shownInsights = Array(((state.shownInsights ?? []) + [a.insight]).suffix(SessionState.shownInsightsKept))
        }
        if !a.coach.isEmpty { state.coach = a.coach }
        if !a.question.isEmpty { state.question = a.question }
        if !a.answer.isEmpty { state.answer = a.answer }
        state.version += 1
        return true
    }

    public mutating func setAnalyzing(_ on: Bool, error: String? = nil) {
        state.analyzing = on
        state.aiError = error
        state.version += 1
    }

    public mutating func setSlideSearch(_ query: String?) {
        state.slideSearch = query
        state.version += 1
    }

    private mutating func startVideo() {
        state.videoStarted = true
        state.videoPaused = false
        state.glitchStartedAt = nil
        state.epoch += 1
    }

    /// What is shown: a requested library slide's step, else the talk's.
    public var currentContent: SlideContent? {
        if let d = state.detour { return d.steps.indices.contains(d.index) ? d.steps[d.index] : nil }
        return current.flatMap { talk.content(of: $0.subslide ?? $0.slide) }
    }

    /// A step's own content (the talk's, never a library slide's): the presenter's step menu lists them all.
    public func content(ofStep i: Int) -> SlideContent? {
        steps.indices.contains(i) ? talk.content(of: steps[i].subslide ?? steps[i].slide) : nil
    }

    /// The assets of the current step and the next `ahead` steps (and of a detour's steps): what the stage must have
    /// as files now, while the presenting folder fills in the background.
    public func assetIDs(ahead: Int = 2) -> [String] {
        var contents: [SlideContent] = []
        if let d = state.detour { contents += d.steps }
        let from = max(0, state.step)
        if from < steps.count {
            contents += steps[from..<min(steps.count, from + ahead + 1)].compactMap { talk.content(of: $0.subslide ?? $0.slide) }
        }
        var seen = Set<String>()
        return contents.flatMap { [$0.media?.assetID, $0.backgroundFilm].compactMap { $0 } }.filter { seen.insert($0).inserted }
    }

    /// The current film doesn't start by itself and hasn't been started yet.
    public var videoWaiting: Bool {
        if case .video(_, let autoplay, _) = currentContent?.media { return !autoplay && !state.videoStarted }
        return false
    }

    /// The film on the stage should be playing now.
    public var videoPlaying: Bool {
        guard case .video = currentContent?.media else { return false }
        return !videoWaiting && !state.videoPaused && !state.blackout
    }

    /// The entrance from the previous step shown to this one (presenter-2 `resolveTransition`).
    public func transition(from previous: Int, to next: Int) -> TransitionStyle {
        guard steps.indices.contains(previous), steps.indices.contains(next) else { return .dissolve }
        let a = steps[previous], b = steps[next]
        let from = talk.content(of: a.subslide ?? a.slide), to = talk.content(of: b.subslide ?? b.slide)
        let chapter = talk.slides.firstIndex { $0.id == b.slide } ?? 0
        return Transitions.resolve(style: to?.transition ?? talk.appearance.transition, from: from, to: to,
                                   sameSlide: a.slide == b.slide, chapter: chapter)
    }

    /// What the stage window may know. Built field by field from the stage's own type, so notes, sources,
    /// the brief and every other private field can't reach the audience (PLAN §2.3).
    public var stage: StageState {
        StageState(step: state.step, count: steps.count, epoch: state.epoch, version: state.version, blackout: state.blackout,
                   insight: state.insight, slide: currentContent.map { StageSlide($0, talk: talk) }, videoPlaying: videoPlaying,
                   videoWaiting: videoWaiting, background: talk.appearance.background, transition: talk.appearance.transition,
                   glitchStartedAt: state.glitchStartedAt, terminalStartedAt: state.terminalStartedAt,
                   insightKind: state.insight.isEmpty ? .insight : state.insightKind ?? .insight,
                   timer: state.timerOnStage == true
                       ? StageTimer(elapsed: state.elapsed, runningSince: state.runningSince, plannedMinutes: talk.settings.duration) : nil,
                   calm: state.calmMotion == true)
    }
}

/// The stage's projection of the session.
public struct StageState: Codable, Equatable, Sendable {
    public var step: Int
    public var count: Int
    public var epoch: Int
    public var version: Int
    public var blackout: Bool
    public var insight: String
    /// How the insight is drawn: a quote in italics, a statement in bold, an insight as it is.
    public var insightKind: InsightKind
    public var slide: StageSlide?
    public var videoPlaying: Bool
    /// A film waits for Next (the stage shows its first frame, without controls).
    public var videoWaiting: Bool
    public var background: Background
    public var transition: TransitionStyle
    /// The easter egg, when running: the stage plays it from this moment.
    public var glitchStartedAt: Date?
    /// A terminal step types from this moment (nil: not started yet, shown empty with its cursor).
    public var terminalStartedAt: Date?
    /// The talk's timer, when the presenter shows it on the stage.
    public var timer: StageTimer?
    /// Calm Motion: the stage moves as with Reduce Motion (plain changes, still backgrounds and background films).
    public var calm: Bool

    public init(step: Int, count: Int, epoch: Int, version: Int, blackout: Bool, insight: String, slide: StageSlide?,
                videoPlaying: Bool, videoWaiting: Bool, background: Background, transition: TransitionStyle, glitchStartedAt: Date? = nil,
                terminalStartedAt: Date? = nil, insightKind: InsightKind = .insight, timer: StageTimer? = nil, calm: Bool = false) {
        self.calm = calm
        self.timer = timer
        self.insightKind = insightKind
        self.glitchStartedAt = glitchStartedAt
        self.terminalStartedAt = terminalStartedAt
        self.step = step
        self.count = count
        self.epoch = epoch
        self.version = version
        self.blackout = blackout
        self.insight = insight
        self.slide = slide
        self.videoPlaying = videoPlaying
        self.videoWaiting = videoWaiting
        self.background = background
        self.transition = transition
    }
}

/// The timer as the audience may see it (presenter-2 `PublicTimer`): how long the talk has run and its planned length.
public struct StageTimer: Codable, Equatable, Sendable {
    /// Seconds the timer ran before `runningSince`.
    public var elapsed: Double
    /// Running since then; nil: stopped.
    public var runningSince: Date?
    /// The planned length in minutes; 0: none.
    public var plannedMinutes: Int

    public init(elapsed: Double, runningSince: Date?, plannedMinutes: Int) {
        self.elapsed = elapsed
        self.runningSince = runningSince
        self.plannedMinutes = plannedMinutes
    }

    public func seconds(at now: Date) -> Double { elapsed + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0) }

    /// Past the planned length.
    public func over(at now: Date) -> Bool { plannedMinutes > 0 && seconds(at: now) > Double(plannedMinutes * 60) }
}

/// The public part of a slide: what the audience sees, and nothing else.
public struct StageSlide: Codable, Equatable, Sendable {
    public var title: String
    public var accent: String
    public var showTitle: Bool
    public var media: Media?
    public var qr: QRCode?
    public var fullscreenMedia: Bool
    public var backgroundFilm: String?
    public var videoBackdrop: Bool
    public var transition: TransitionStyle?
    /// The film's captions on the chosen track (public: the audience sees them).
    public var captions: [Cue]?

    public init(_ c: SlideContent, talk: Talk? = nil) {
        title = c.title
        accent = c.accent
        showTitle = c.showTitle
        media = c.media
        qr = c.qr
        fullscreenMedia = c.fullscreenMedia
        backgroundFilm = c.backgroundFilm
        videoBackdrop = c.videoBackdrop
        transition = c.transition
        if let track = c.captionTrack, case .video(let asset, _, _)? = c.media {
            captions = talk?.asset(asset)?.captions?.cues(track: track)
        }
    }

    /// The assets this slide shows (its image or film, its background film).
    public var assetIDs: [String] { [media?.assetID, backgroundFilm].compactMap { $0 } }
}

extension Session {
    /// A terminal step that has typed, thought and held, and may move on by itself (not held, not black, not told to stay).
    public func terminalShouldAdvance(at now: Date) -> Bool {
        guard case .terminal(let prompt, let thinking, let auto)? = currentContent?.media, auto, let start = state.terminalStartedAt,
              !state.held, !state.blackout, state.detour == nil else { return false }
        return Terminal.frame(prompt, elapsed: now.timeIntervalSince(start), thinking: thinking).done
    }
}
