import DrommerCore

/// Which effect a step change uses (a port of presenter-2 `shared/transitions.ts` `resolveTransition`).
public enum Transitions {
    /// - `style`: the slide's own entrance, else the talk's.
    /// - `sameSlide`: both steps belong to the same main slide (presenter-2's "same chapter").
    /// - `chapter`: the index of the main slide being entered, for Automatic's rotation between sections.
    public static func resolve(style: TransitionStyle, from: SlideContent?, to: SlideContent?, sameSlide: Bool, chapter: Int) -> TransitionStyle {
        // The opening stays quiet whatever is chosen: terminal text, and the intro film after it.
        if from?.media?.kind == .terminal || to?.media?.kind == .terminal { return .dissolve }
        // An embedded page can't be captured into particles.
        if style == .particles, from?.media?.kind == .web || to?.media?.kind == .web { return .dissolve }
        if style != .auto { return style }
        if sameSlide { return .morph }
        if from?.qr != nil || to?.qr != nil || from?.media?.kind == .web || to?.media?.kind == .web { return .dissolve }
        let sequence: [TransitionStyle] = [.cinema, .glide, .portal, .prism, .dissolve]
        return sequence[((chapter % sequence.count) + sequence.count) % sequence.count]
    }
}
