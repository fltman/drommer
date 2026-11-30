import CoreAudio
import DrommerStage
import Foundation
import Observation

/// The name of the Mac's default sound output, for the check before presenting. Read once off the main thread and
/// kept; read again when the default output changes (a listener on the system object). The preflight sheet used to ask
/// CoreAudio synchronously in every body evaluation, on the main thread (coordinator 2026-11-26: wrong whatever it
/// costs). The read is timed as preflight.audio in Debug runs.
@MainActor @Observable
final class OutputDevice {
    static let shared = OutputDevice()

    /// nil until the first read, or when there is no output device.
    private(set) var name: String?
    @ObservationIgnored private var watching = false

    /// Starts the first read and the listener (once; at launch).
    func watch() {
        guard !watching else { return }
        watching = true
        refresh()
        var address = Self.defaultOutput
        // The block is made outside this @MainActor class (CoreAudioListener): CoreAudio calls it on the utility queue.
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.global(qos: .utility),
                                            CoreAudioListener.block { Task { @MainActor in OutputDevice.shared.refresh() } })
    }

    private func refresh() {
        Task.detached(priority: .utility) {
            let read = StepTimings.shared.measure("preflight.audio") { OutputDevice.readName() }
            await MainActor.run { OutputDevice.shared.name = read }
        }
    }

    nonisolated private static var defaultOutput: AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    nonisolated private static func readName() -> String? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = defaultOutput
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return nil }
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioObjectPropertyName
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let n = name?.takeRetainedValue() else { return nil }
        return n as String
    }
}
