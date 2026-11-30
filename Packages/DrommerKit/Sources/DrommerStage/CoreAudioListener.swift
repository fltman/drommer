import CoreAudio

/// A CoreAudio property listener block, made here, outside any actor. CoreAudio calls a listener on the queue it was
/// given, never the main thread. A closure written inside a @MainActor type takes that type's isolation, and Swift 6
/// checks it when the closure runs: CoreAudio calling it on its queue then traps (EXC_BREAKPOINT in
/// _dispatch_assert_queue_fail under OutputDevice.watch, three crashes of the guest copy on 2026-11-30 when the Mac's
/// default output changed). `changed` is @Sendable, so it carries no isolation; hop to the main actor inside it.
public enum CoreAudioListener {
    public nonisolated static func block(_ changed: @escaping @Sendable () -> Void) -> AudioObjectPropertyListenerBlock {
        { _, _ in changed() }
    }
}
