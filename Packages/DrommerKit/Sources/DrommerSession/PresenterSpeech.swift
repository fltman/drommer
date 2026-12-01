import Foundation

/// What the presenter is told through VoiceOver as the talk changes, whatever changed it: a key, a clicker, the
/// presenter's buttons, the phone, an agent or the voice (2026-12-01; before, only the window's own hold and blackout
/// were said). The app puts these into words (PresentationController) and says them as one announcement.
public enum PresenterSpoken: Equatable, Sendable {
    /// A step of the talk: its number from 1, the number of steps, and its title (empty: none).
    case step(number: Int, count: Int, title: String)
    /// A library slide asked for by voice, shown on top of the talk.
    case librarySlide(title: String)
    case held(Bool)
    case blackout(Bool)
    case timer(running: Bool)
    case twoMinutesLeft
    case timeUp
    /// A new live insight on the stage (its line with the emphasis marks; the app says the words).
    case insight(String)
}

public enum PresenterSpeech {
    /// What changed between two states of the same presentation that the speaker should hear. Nothing for the first
    /// state (Present or Continue: the presenter window opens with the step on it).
    public static func changes(from old: Session?, to new: Session) -> [PresenterSpoken] {
        guard let old else { return [] }
        var out: [PresenterSpoken] = []
        if old.state.step != new.state.step || old.state.detour != new.state.detour {
            let title = new.currentContent?.title ?? ""
            out.append(new.state.detour != nil ? .librarySlide(title: title)
                                               : .step(number: new.state.step + 1, count: new.steps.count, title: title))
        }
        if !new.state.insight.isEmpty, new.state.insight != old.state.insight { out.append(.insight(new.state.insight)) }
        if old.state.held != new.state.held { out.append(.held(new.state.held)) }
        if old.state.blackout != new.state.blackout { out.append(.blackout(new.state.blackout)) }
        if (old.state.runningSince == nil) != (new.state.runningSince == nil) { out.append(.timer(running: new.state.runningSince != nil)) }
        return out
    }

    /// The planned time's cues as the timer goes from `before` to `now` seconds: two minutes left (for a talk planned
    /// at over five minutes), then the time is up. Each is said once, as the timer passes it.
    public static func timeCues(from before: Double, to now: Double, plannedMinutes: Int) -> [PresenterSpoken] {
        let end = Double(plannedMinutes * 60)
        var out: [PresenterSpoken] = []
        if plannedMinutes > 5, before < end - 120, now >= end - 120, now < end { out.append(.twoMinutesLeft) }
        if before < end, now >= end { out.append(.timeUp) }
        return out
    }
}
