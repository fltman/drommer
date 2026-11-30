import Foundation
import os

/// Named steps timed for performance runs, with an os_signpost interval at each (always: cheap, and what a later
/// xctrace run with the os_signpost instrument reads). The timings themselves are recorded only when a Debug build
/// turns them on (-DrommerTestHitchMeter YES, App/HitchMeter.swift); GET /api/v1/status shows them under "debug" →
/// "steps": per name the count, the total and the worst, in milliseconds. A Release build only signposts.
public final class StepTimings: @unchecked Sendable {
    public static let shared = StepTimings()
    public static let signposter = OSSignposter(subsystem: "com.brattoo.drommer", category: "steps")

    private let lock = NSLock()
    private var on = false
    private var steps: [String: (count: Int, total: Double, worst: Double)] = [:]

    public init() {}

    public var enabled: Bool {
        get { lock.withLock { on } }
        set { lock.withLock { on = newValue } }
    }

    public func record(_ name: String, ms: Double) {
        lock.withLock {
            guard on else { return }
            var s = steps[name] ?? (0, 0, 0)
            s.count += 1
            s.total += ms
            s.worst = max(s.worst, ms)
            steps[name] = s
        }
    }

    /// Runs `body` inside a signpost interval named `name`, and records how long it took when timings are on.
    @discardableResult
    public func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        let state = Self.signposter.beginInterval(name)
        let start = ContinuousClock.now
        defer {
            Self.signposter.endInterval(name, state)
            let d = ContinuousClock.now - start
            record("\(name)", ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        }
        return try body()
    }

    /// Forgets every step's numbers, so a run can measure one thing at a time (e2e-present-frame's Presents).
    public func reset() { lock.withLock { steps = [:] } }

    public var json: [String: Any] {
        lock.withLock {
            steps.mapValues { ["count": $0.count, "totalMs": ($0.total * 10).rounded() / 10, "worstMs": ($0.worst * 10).rounded() / 10] as [String: Any] }
        }
    }
}
