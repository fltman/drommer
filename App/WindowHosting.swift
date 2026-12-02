import AppKit
import DrommerStage
import SwiftUI

extension NSWindow {
    /// Hosts a SwiftUI view in a window whose size the window decides, never the content: a view that fills what it
    /// gets (a list, a split view, the stage) has no size of its own, and an NSHostingController would otherwise shrink
    /// the window to almost nothing (found 2026-11-25: the stage in rehearsal mode and the library window).
    func host<V: View>(_ view: V, _ chrome: Chrome) {
        let frame = self.frame
        let hosting = CountedHosting(rootView: view.chromeTint(chrome))
        hosting.sizingOptions = []
        contentViewController = hosting
        setFrame(frame, display: false)
    }

    /// Restores the window's saved frame, but never smaller than `minimum`: a frame saved while a window had shrunk
    /// (the library at 42×0, found 2026-11-25 in the phase 4 test) would otherwise come back every launch.
    func restoreFrame(_ name: String, minimum: NSSize, otherwise size: NSSize) {
        setFrameAutosaveName(name)
        contentMinSize = minimum
        let content = contentRect(forFrameRect: frame).size
        if content.width < minimum.width || content.height < minimum.height {
            setContentSize(size)
            center()
        }
    }
}

/// Which of Drömmer's two accents a window's controls are tinted with (2026-12-01, Anders: "a user's system accent must
/// not change Drömmer's identity colour"). macOS gives an app's own AccentColor only while the system accent is
/// Multicolor; with any other choice the system's colour wins wherever a window sets none, so every window root sets
/// one here. scripts/check-colours.py allows SwiftUI hosting nowhere else.
enum Chrome {
    /// The always-dark windows: Nattblå (5.7 : 1 on the panel). A control that puts white text on it (a segmented
    /// control) takes the fill itself, where it is drawn.
    case dark
    /// Settings, sheets and questions, on the system's dark grey (always dark since 2026-12-02): Nattblå, as the dark
    /// windows; a control that puts white text on it takes the fill itself.
    case system
    /// The stage: the talk's own design, untouched.
    case stage
}

extension View {
    @ViewBuilder func chromeTint(_ chrome: Chrome) -> some View {
        switch chrome {
        case .dark: tint(Theme.accent)
        case .system: tint(Theme.accent)
        case .stage: self
        }
    }
}

/// A SwiftUI view as a window's content controller, tinted for its chrome.
@MainActor func hostingController<V: View>(_ view: V, _ chrome: Chrome) -> NSHostingController<some View> {
    NSHostingController(rootView: view.chromeTint(chrome))
}

/// A SwiftUI view as a window's content view, tinted for its chrome.
@MainActor func hostingView<V: View>(_ view: V, _ chrome: Chrome) -> NSHostingView<some View> {
    NSHostingView(rootView: view.chromeTint(chrome))
}

/// A hosting controller counted in LiveObjects ("hosting"), so a run sees whether closed windows' views stay alive.
final class CountedHosting<V: View>: NSHostingController<V> {
    override init(rootView: V) {
        super.init(rootView: rootView)
        LiveObjects.shared.born("hosting")
    }
    @MainActor required dynamic init?(coder: NSCoder) { fatalError("not from a nib") }
    deinit { LiveObjects.shared.died("hosting") }

    // SwiftUI's layout pass for this window (where its view graph is brought up to date), timed per root view as
    // layout.<View> when the step timer is on (Debug runs; PERFORMANCE-NOTES, the first frame at Present).
    private var layoutStarted: ContinuousClock.Instant?
    override func viewWillLayout() {
        if StepTimings.shared.enabled { layoutStarted = .now }
        super.viewWillLayout()
    }
    override func viewDidLayout() {
        super.viewDidLayout()
        guard let started = layoutStarted else { return }
        layoutStarted = nil
        let d = ContinuousClock.now - started
        StepTimings.shared.record("layout.\(V.self)", ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    }
}
