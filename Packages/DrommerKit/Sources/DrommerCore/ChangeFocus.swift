import Foundation

/// The step a change made out of the person's hands (the editor chat's) brings into view (COMFORT 56): what it added,
/// or else what it changed, is selected and shown, unless the person chose something else while it worked: a late
/// result never takes the selection (COMFORT 77).
public enum ChangeFocus {
    /// The steps (slides and subslides) in the talk's order, with their content.
    static func steps(_ talk: Talk) -> [(id: UUID, content: SlideContent)] {
        talk.slides.flatMap { s in [(s.id, s.content)] + s.subslides.map { ($0.id, $0.content) } }
    }

    /// The first step in `after` that `before` hadn't; otherwise the first whose content changed. Nil when the change
    /// only removed or moved steps, or touched only the talk's settings.
    public static func step(before: Talk, after: Talk) -> UUID? {
        let old = Dictionary(steps(before).map { ($0.id, $0.content) }, uniquingKeysWith: { a, _ in a })
        let new = steps(after)
        if let added = new.first(where: { old[$0.id] == nil }) { return added.id }
        return new.first { step in old[step.id].map { $0 != step.content } ?? false }?.id
    }

    /// What to select once the change is in: its step, unless the selection is no longer what it was when the change
    /// was asked for, or that step is already the selection.
    public static func select(before: Talk, after: Talk, selectedAtRequest: Set<UUID>, selectedNow: Set<UUID>) -> UUID? {
        guard selectedNow == selectedAtRequest, let id = step(before: before, after: after), selectedNow != [id] else { return nil }
        return id
    }
}
