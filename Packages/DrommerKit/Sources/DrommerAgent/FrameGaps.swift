/// Gaps between display frames, for performance runs: the Debug build's hitch meter (App/HitchMeter.swift,
/// `-DrommerTestHitchMeter YES`) feeds it each display-link tick on the main thread, and GET /api/v1/status shows it
/// under "debug" in that build only. A gap over 50 ms is a hitch you can see (three frames at 60 Hz); over 250 ms the
/// window has stopped. A test run reads it before and after a phase (scrolling, presenting) and takes the difference,
/// so nothing is ever reset. Gaps over 5 s count as a pause (the Mac asleep, the display off), not as a hitch.
public struct FrameGaps: Sendable, Equatable {
    public private(set) var frames = 0
    public private(set) var over50 = 0
    public private(set) var over100 = 0
    public private(set) var over250 = 0
    public private(set) var pauses = 0
    /// The longest gap that wasn't a pause, in milliseconds.
    public private(set) var worstMs = 0.0
    private var last: Double?

    public init() {}

    /// One display frame, at `time` seconds (the display link's timestamp).
    public mutating func frame(at time: Double) {
        defer { last = time }
        frames += 1
        guard let last, time > last else { return }
        let ms = (time - last) * 1000
        if ms > 5000 { pauses += 1; return }
        if ms > 50 { over50 += 1 }
        if ms > 100 { over100 += 1 }
        if ms > 250 { over250 += 1 }
        worstMs = max(worstMs, ms)
    }

    public var json: [String: Any] {
        ["frames": frames, "over50ms": over50, "over100ms": over100, "over250ms": over250, "pauses": pauses,
         "worstMs": (worstMs * 10).rounded() / 10]
    }
}
