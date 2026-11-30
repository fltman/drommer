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

    /// The gaps and the named steps start again from nothing (POST /api/v1/debug/timings-reset), so the worst gap is
    /// this run's, not the worst since launch.
    func reset() {
        gaps = FrameGaps()
        StepTimings.shared.reset()
    }

    var status: [String: Any]? { link == nil ? nil : ["hitches": gaps.json, "steps": StepTimings.shared.json, "memory": Self.memory] }

    /// What the app holds: its physical footprint (as Activity Monitor's Memory), and the stage's decoded pictures.
    static var memory: [String: Any] {
        let held = StagePictures.held
        return ["footprintMB": (footprint() / 104_857.6).rounded() / 10, "pictures": held.count,
                "pictureMB": (Double(held.bytes) / 104_857.6).rounded() / 10,
                "windows": NSApp.windows.count, "visibleWindows": NSApp.windows.filter(\.isVisible).count,
                "documents": NSDocumentController.shared.documents.count, "live": LiveObjects.shared.json,
                // Where the footprint is (the open leak, 2026-11-26): malloc's bytes in use and kept, the graphics and media
                // memory macOS charges to this process (IOSurfaces, Metal, decoders: there is no API to count IOSurfaces,
                // but the kernel's ledger for them is in the process's own task_vm_info), and the layers in its windows.
                // All read in-process, no task port to another process, no Developer Mode.
                "mallocInUseMB": mb(Double(malloc.inUse)), "mallocAllocatedMB": mb(Double(malloc.allocated)),
                "graphicsMB": mb(Double(vm.graphics)), "mediaMB": mb(Double(vm.media)), "layers": layerCount()]
    }

    private static func mb(_ bytes: Double) -> Double { (bytes / 104_857.6).rounded() / 10 }

    /// All malloc zones: the bytes handed out and the bytes malloc holds from the system for them.
    static var malloc: (inUse: Int, allocated: Int) {
        var s = malloc_statistics_t()
        malloc_zone_statistics(nil, &s)
        return (Int(s.size_in_use), Int(s.size_allocated))
    }

    /// The kernel's ledgers for this process's graphics and media memory (task_vm_info of mach_task_self).
    static var vm: (graphics: Int64, media: Int64) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return r == KERN_SUCCESS ? (Int64(info.ledger_tag_graphics_footprint), Int64(info.ledger_tag_media_footprint)) : (0, 0)
    }

    /// The Core Animation layers under every window's frame view (a layer tree that grows per Present/Stop would show).
    static func layerCount() -> Int {
        func count(_ l: CALayer) -> Int { 1 + (l.sublayers ?? []).reduce(0) { $0 + count($1) } }
        return NSApp.windows.compactMap { $0.contentView?.superview?.layer ?? $0.contentView?.layer }.reduce(0) { $0 + count($1) }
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
