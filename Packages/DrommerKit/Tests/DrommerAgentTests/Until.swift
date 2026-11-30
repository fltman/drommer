/// Waits until `condition` holds, in cancellable 1 ms steps, with no count or deadline of its own: the suite's time
/// limit is the only ceiling. A test that yielded or slept a fixed number of times and then checked could check before
/// the event on a busy Mac (Jämmer's finding, 2026-11-30); this one waits for the event itself.
@MainActor func until(_ condition: () -> Bool) async throws {
    while !condition() { try await Task.sleep(for: .milliseconds(1)) }
}
