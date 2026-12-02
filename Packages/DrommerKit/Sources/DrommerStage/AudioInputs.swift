import CoreAudio
import Foundation

/// The Mac's sound inputs, for choosing which microphone Listen takes (presenter-2's microphone picker, 2026-12-02).
/// Reading the list asks for no permission and opens no microphone; only Listen does.
public enum AudioInputs {
    public struct Device: Hashable, Sendable {
        /// CoreAudio's stable id for the device, kept between launches.
        public let uid: String
        public let name: String
        public let id: AudioDeviceID
        public init(uid: String, name: String, id: AudioDeviceID) { self.uid = uid; self.name = name; self.id = id }
    }

    /// Every device with an input stream, in CoreAudio's order. Call off the main thread.
    public static func list() -> [Device] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            var streams = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput,
                                                     mElement: kAudioObjectPropertyElementMain)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &bytes) == noErr, bytes > 0,
                  let uid = string(id, kAudioDevicePropertyDeviceUID), let name = string(id, kAudioObjectPropertyName) else { return nil }
            return Device(uid: uid, name: name, id: id)
        }
    }

    /// The device Listen takes: the chosen one while it is connected; nil, the system's default input, when nothing is
    /// chosen or the chosen one is gone (a headset unplugged since).
    public static func resolve(chosen: String, among devices: [Device]) -> Device? {
        chosen.isEmpty ? nil : devices.first { $0.uid == chosen }
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let s = value?.takeRetainedValue() else { return nil }
        return s as String
    }
}
