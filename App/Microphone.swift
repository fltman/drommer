import CoreAudio
import DrommerStage
import Foundation
import Observation

/// Which microphone Listen takes (presenter-2's microphone picker, 2026-12-02): the system's default, or one input
/// chosen in the presenter's voice bar and remembered by its CoreAudio uid. The list is read off the main thread and
/// again when devices come and go; reading it asks for no permission and opens nothing.
@MainActor @Observable
final class Microphone {
    static let shared = Microphone()

    private(set) var inputs: [AudioInputs.Device] = []
    /// The chosen input's uid; empty: the system's default.
    private(set) var chosen = UserDefaults.standard.string(forKey: "DrommerMicrophone") ?? ""
    /// Its name when it was chosen, to show while it is unplugged.
    private(set) var chosenName = UserDefaults.standard.string(forKey: "DrommerMicrophoneName") ?? ""
    @ObservationIgnored private var watching = false

    func watch() {
        guard !watching else { return }
        watching = true
        refresh()
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.global(qos: .utility),
                                            CoreAudioListener.block { Task { @MainActor in Microphone.shared.refresh() } })
    }

    private func refresh() {
        Task.detached(priority: .utility) {
            let list = AudioInputs.list()
            await MainActor.run { Microphone.shared.inputs = list }
        }
    }

    func choose(_ uid: String) {
        chosen = uid
        chosenName = inputs.first { $0.uid == uid }?.name ?? ""
        UserDefaults.standard.set(uid, forKey: "DrommerMicrophone")
        UserDefaults.standard.set(chosenName, forKey: "DrommerMicrophoneName")
    }

    /// The device Listen takes now: nil is the system's default (nothing chosen, or the chosen one is unplugged).
    var forListening: AudioDeviceID? { AudioInputs.resolve(chosen: chosen, among: inputs)?.id }

    /// The chosen one is not connected now.
    var chosenIsGone: Bool { !chosen.isEmpty && AudioInputs.resolve(chosen: chosen, among: inputs) == nil }
}
