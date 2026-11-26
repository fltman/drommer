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

    var status: [String: Any]? { link == nil ? nil : ["hitches": gaps.json, "steps": StepTimings.shared.json, "memory": Self.memory] }

    /// What the app holds: its physical footprint (as Activity Monitor's Memory), and the stage's decoded pictures.
    static var memory: [String: Any] {
        let held = StagePictures.held
        return ["footprintMB": (footprint() / 104_857.6).rounded() / 10, "pictures": held.count,
                "pictureMB": (Double(held.bytes) / 104_857.6).rounded() / 10,
                "windows": NSApp.windows.count, "visibleWindows": NSApp.windows.filter(\.isVisible).count,
                "documents": NSDocumentController.shared.documents.count, "live": LiveObjects.shared.json]
    }

    static func footprint() -> Double {
        var info = rusage_info_v4()
        let r = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0) }
        }
        return r == 0 ? Double(info.ri_phys_footprint) : 0
    }

    /// Hands freed memory back to the system (malloc's own caches), and says how much the footprint fell: what is left
    /// after that is held by something.
    static func pressureRelief() -> [String: Any] {
        let before = footprint()
        let released = malloc_zone_pressure_relief(nil, 0)
        let after = footprint()
        return ["beforeMB": (before / 104_857.6).rounded() / 10, "afterMB": (after / 104_857.6).rounded() / 10,
                "releasedMB": (Double(released) / 104_857.6).rounded() / 10]
    }
}
#endif
