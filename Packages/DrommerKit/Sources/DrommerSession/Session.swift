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
    /// The live insight on the stage (empty: none).
    public var insight: String
    /// A film without autoplay has been started on this step (the first Next starts it, presenter-2 `videoWaiting`).
    public var videoStarted: Bool
    public var videoPaused: Bool
    /// Ids of the latest commands, so the same command sent twice (a phone retrying) moves only once.
    public var recentCommands: [String]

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
        insight = ""
        videoStarted = false
        videoPaused = false
        recentCommands = []
    }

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
    case clearInsight
    /// Plays or pauses the current slide's film; a film waiting for its start begins.
    case video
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

    public init(presenting talk: Talk) {
        self.talk = talk
        steps = StepRef.steps(of: talk)
        state = SessionState(talkID: talk.id)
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

    /// Applies a command. Returns false when a command with the same id was already applied (nothing changes).
    @discardableResult
    public mutating func apply(_ command: SessionCommand, id: String? = nil, at now: Date = Date()) throws(SessionError) -> Bool {
        if let id {
            guard !state.recentCommands.contains(id) else { return false }
        }
        switch command {
        case .next:
            if videoWaiting { startVideo() } else if state.step < steps.count - 1 { show(state.step + 1) }
        case .prev:
            if state.step > 0 { show(state.step - 1) }
        case .goto(let target):
            guard steps.indices.contains(target) else {
                throw SessionError("no_such_step", "There is no step \(target); the talk has \(steps.count) (0–\(max(0, steps.count - 1))).")
            }
            show(target)
        case .hold:
            state.held.toggle()
            state.epoch += 1
        case .blackout:
            state.blackout.toggle()
        case .timer:
            if let since = state.runningSince {
                state.elapsed += now.timeIntervalSince(since)
                state.runningSince = nil
            } else {
                state.runningSince = now
            }
        case .clearInsight:
            state.insight = ""
        case .video:
            guard case .video = currentContent?.media else { throw SessionError("no_film", "This slide has no film.") }
            if videoWaiting { startVideo() } else { state.videoPaused.toggle() }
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
        state.epoch += 1
        state.insight = ""
        state.videoStarted = false
        state.videoPaused = false
    }

    private mutating func startVideo() {
        state.videoStarted = true
        state.videoPaused = false
        state.epoch += 1
    }

    public var currentContent: SlideContent? { current.flatMap { talk.content(of: $0.subslide ?? $0.slide) } }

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
                   insight: state.insight, slide: currentContent.map(StageSlide.init), videoPlaying: videoPlaying,
                   videoWaiting: videoWaiting, background: talk.appearance.background, transition: talk.appearance.transition)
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
    public var slide: StageSlide?
    public var videoPlaying: Bool
    /// A film waits for Next (the stage shows its first frame, without controls).
    public var videoWaiting: Bool
    public var background: Background
    public var transition: TransitionStyle

    public init(step: Int, count: Int, epoch: Int, version: Int, blackout: Bool, insight: String, slide: StageSlide?,
                videoPlaying: Bool, videoWaiting: Bool, background: Background, transition: TransitionStyle) {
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

    public init(_ c: SlideContent) {
        title = c.title
        accent = c.accent
        showTitle = c.showTitle
        media = c.media
        qr = c.qr
        fullscreenMedia = c.fullscreenMedia
        backgroundFilm = c.backgroundFilm
        videoBackdrop = c.videoBackdrop
        transition = c.transition
    }
}
