import AppKit
import DrommerStage
import SwiftUI

extension NSWindow {
    /// Hosts a SwiftUI view in a window whose size the window decides, never the content: a view that fills what it
    /// gets (a list, a split view, the stage) has no size of its own, and an NSHostingController would otherwise shrink
    /// the window to almost nothing (found 2026-11-25: the stage in rehearsal mode and the library window).
    func host<V: View>(_ view: V) {
        let frame = self.frame
        let hosting = CountedHosting(rootView: view)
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
