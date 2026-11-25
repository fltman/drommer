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
            if state.step < steps.count - 1 { show(state.step + 1) }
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
    }

    /// What the stage window may know. Built field by field from the stage's own type, so notes, sources,
    /// the brief and every other private field can't reach the audience (PLAN §2.3).
    public var stage: StageState {
        StageState(step: state.step, count: steps.count, epoch: state.epoch, version: state.version, blackout: state.blackout,
                   insight: state.insight, slide: current.flatMap { talk.content(of: $0.subslide ?? $0.slide) }.map(StageSlide.init),
                   background: talk.appearance.background, transition: talk.appearance.transition)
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
    public var background: Background
    public var transition: TransitionStyle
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
