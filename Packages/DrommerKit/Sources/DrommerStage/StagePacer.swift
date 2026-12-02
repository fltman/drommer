import DrommerCore
import DrommerSession
import Foundation
import Observation

/// What the audience sees changes at most three times in any second (WCAG 2.3.1; SIBLINGS "Inget blinkar mer än tre
/// gånger i sekunden"). A change that counts is a new slide, the blackout on or off, poll results shown or hidden, the
/// easter egg on or off: each can turn the whole picture from light to dark. The first one after a quiet third of a
/// second shows at once (a single Next is never delayed); one that comes sooner waits for the end of that third, and
/// only the newest waiting one is shown, so five fast Nexts from the phone, a clicker or an agent show as two changes,
/// the first and the last, and a blackout pressed on and off within a third shows as nothing. Anything else (an
/// insight, a film starting) shows at once when nothing waits, and travels with the waiting change when something does.
/// The presenter window is not paced: it is the speaker's, and shows every press.
public struct StagePacer<Frame: Equatable & Sendable>: Sendable {
    /// A little over a third of a second, so three counted changes never fit into one second (0, ⅓, ⅔ and 1 would be four).
    public static var interval: TimeInterval { 0.35 }

    public private(set) var shown: Frame?
    public private(set) var waiting: Frame?
    private var lastCounted: Date?
    private let counts: @Sendable (Frame, Frame) -> Bool

    /// `counts` says whether going from the first frame to the second is a change the audience could see as a flash.
    public init(counts: @escaping @Sendable (Frame, Frame) -> Bool) { self.counts = counts }

    /// A new frame from the session; what the stage shows now, or nil when it waits (look again at `wakeAt`).
    public mutating func offer(_ frame: Frame, at now: Date) -> Frame? {
        guard let current = shown else {
            shown = frame
            lastCounted = now
            return frame
        }
        if waiting != nil {
            waiting = frame
            return nil
        }
        guard frame != current else { return nil }
        guard counts(current, frame) else {
            shown = frame
            return frame
        }
        if let last = lastCounted, now.timeIntervalSince(last) < Self.interval {
            waiting = frame
            return nil
        }
        shown = frame
        lastCounted = now
        return frame
    }

    /// When the waiting frame may show; nil when nothing waits.
    public var wakeAt: Date? {
        guard waiting != nil, let lastCounted else { return nil }
        return lastCounted.addingTimeInterval(Self.interval)
    }

    /// The waiting frame, if its time has come; nil otherwise.
    public mutating func tick(at now: Date) -> Frame? {
        guard let frame = waiting, let wake = wakeAt, now >= wake else { return nil }
        waiting = nil
        guard let current = shown, frame != current else { return nil }   // pressed on and off: nothing to show
        if counts(current, frame) { lastCounted = now }
        shown = frame
        return frame
    }
}

/// What the stage window draws: the session's stage, its entrance, and the poll plate.
public struct StageFrame: Equatable, Sendable {
    public var stage: StageState
    public var transition: TransitionStyle
    public var poll: StagePoll?

    public init(stage: StageState, transition: TransitionStyle, poll: StagePoll?) {
        self.stage = stage
        self.transition = transition
        self.poll = poll
    }

    /// The film the stage plays when it shows this frame, and whether it plays: the player follows what the paced
    /// stage shows, never the session, so a film's sound never comes before its picture, and a film step skipped
    /// while a change waited never sounds at all.
    public var film: FilmCue? {
        guard case .video(let asset, _, _)? = stage.slide?.media else { return nil }
        return FilmCue(asset: asset, playing: stage.videoPlaying)
    }

    /// The changes that can turn the whole picture: a new slide, blackout, results shown or hidden, the poll plate on
    /// or off, the easter egg on or off.
    public static func counts(_ a: StageFrame, _ b: StageFrame) -> Bool {
        a.stage.step != b.stage.step || a.stage.slide != b.stage.slide || a.stage.blackout != b.stage.blackout
            || (a.poll?.counts != nil) != (b.poll?.counts != nil) || (a.poll?.open ?? false) != (b.poll?.open ?? false)
            || (a.stage.glitchStartedAt != nil) != (b.stage.glitchStartedAt != nil)
    }
}

/// What the stage's one film player should do for a shown frame.
public struct FilmCue: Equatable, Sendable {
    public var asset: String
    public var playing: Bool
}

/// The stage window's pacer: offered every frame the session makes, it shows them no faster than `StagePacer` allows
/// and wakes itself for a waiting one. `onShow` hears each frame as it is shown (the film player follows it).
@MainActor
@Observable
public final class PacedStage {
    public private(set) var shown: StageFrame?
    @ObservationIgnored private var pacer = StagePacer<StageFrame>(counts: StageFrame.counts)
    @ObservationIgnored private var wake: Task<Void, Never>?
    @ObservationIgnored public var onShow: ((StageFrame) -> Void)?
    /// The last events, newest last (2026-12-02, a film told to play that didn't: Debug's film-state reads them).
    public static private(set) var trail: [String] = []

    public init() { LiveObjects.shared.born("PacedStage") }
    deinit { LiveObjects.shared.died("PacedStage") }

    public func offer(_ frame: StageFrame) {
        let f = pacer.offer(frame, at: Date())
        note("offer", frame, f == nil ? "waits" : "shows")
        if let f { show(f) }
        schedule()
    }

    private func show(_ f: StageFrame) {
        shown = f
        note("show", f, onShow == nil ? "no listener" : "")
        onShow?(f)
    }

    private func note(_ what: String, _ f: StageFrame, _ more: String) {
        #if DEBUG
        let t = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 100)
        let film = f.film.map { $0.playing ? "film playing" : "film paused" } ?? "no film"
        Self.trail.append(String(format: "%.3f %@ step %d %@ %@", t, what, f.stage.step, film, more))
        if Self.trail.count > 16 { Self.trail.removeFirst() }
        #endif
    }

    /// The stage window is gone: the wake ends and the callback is let go, so nothing it captured (a view holding
    /// this pacer, 2026-11-26: one PacedStage and 11 MB a Present/Stop) can keep the pacer alive.
    public func stop() {
        wake?.cancel()
        wake = nil
        onShow = nil
    }

    /// A new talk: nothing shown, nothing waiting.
    public func reset() {
        wake?.cancel()
        wake = nil
        pacer = StagePacer<StageFrame>(counts: StageFrame.counts)
        shown = nil
    }

    private func schedule() {
        wake?.cancel()
        guard let at = pacer.wakeAt else { wake = nil; return }
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self else { return }
            let f = self.pacer.tick(at: Date())
            if let f { self.note("tick", f, "") }
            if let f { self.show(f) }
            self.schedule()
        }
    }
}
