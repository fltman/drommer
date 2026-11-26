#if DEBUG
import AppKit
import DrommerAgent
import DrommerStage
import QuartzCore

/// Debug builds only, compiled out of Release (scripts/check-debug-only.py checks every `DrommerTest…` use):
/// `-DrommerTestHitchMeter YES` starts a display link on the main screen at launch and counts the gaps between its
/// ticks (FrameGaps). The ticks come on the main thread, so a gap is the main thread being too busy to draw: the
/// hitches you would see while scrolling the slide list or presenting. GET /api/v1/status shows them under
/// "debug" → "hitches"; scripts/e2e-perf.sh reads them before and after each phase. Measures only; changes nothing.
@MainActor
final class DrommerTestHitchMeter: NSObject {
    static let shared = DrommerTestHitchMeter()
    private(set) var gaps = FrameGaps()
    private var link: CADisplayLink?

    static var wanted: Bool { UserDefaults.standard.bool(forKey: "DrommerTestHitchMeter") }

    func start() {
        guard link == nil, let screen = NSScreen.main else { return }
        // The named steps' timings too (StepTimings: what afterChange, Present and a save spend on the main thread).
        StepTimings.shared.enabled = true
        let l = screen.displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick(_ l: CADisplayLink) { gaps.frame(at: l.timestamp) }

    var status: [String: Any]? { link == nil ? nil : ["hitches": gaps.json, "steps": StepTimings.shared.json] }
}
#endif
