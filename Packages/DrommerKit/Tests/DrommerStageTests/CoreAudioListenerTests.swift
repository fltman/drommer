import CoreAudio
import Dispatch
import Synchronization
import Testing
@testable import DrommerStage

@Suite struct CoreAudioListenerTests {
    /// The crash of 2026-11-30: a listener made on the main actor and called by CoreAudio on its own queue. Made through
    /// CoreAudioListener it carries no isolation, so the call runs (an isolated closure would trap here).
    @MainActor @Test func aListenerMadeOnTheMainActorRunsOnCoreAudiosQueue() async {
        let calls = Atomic<Int>(0)
        let block = CoreAudioListener.block { calls.add(1, ordering: .relaxed) }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .utility).async {
                var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                         mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
                block(1, &address)
                done.resume()
            }
        }
        #expect(calls.load(ordering: .relaxed) == 1)
    }
}
