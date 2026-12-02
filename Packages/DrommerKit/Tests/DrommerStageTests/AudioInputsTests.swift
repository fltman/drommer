import Foundation
import Testing
@testable import DrommerStage

/// The microphone Listen takes (2026-12-02): the chosen one while it is connected, otherwise the system's default.
/// Only the choice is tested with invented devices; listing the Mac's own inputs opens nothing, and its names are not
/// recorded.
@Suite struct AudioInputsTests {
    let built = AudioInputs.Device(uid: "BuiltInMicrophoneDevice", name: "Invented Built-in", id: 41)
    let headset = AudioInputs.Device(uid: "InventedHeadset:1", name: "Invented Headset", id: 77)

    @Test func theChosenMicrophoneWhileItIsThereOtherwiseTheDefault() {
        #expect(AudioInputs.resolve(chosen: "InventedHeadset:1", among: [built, headset]) == headset)
        #expect(AudioInputs.resolve(chosen: "", among: [built, headset]) == nil, "nothing chosen: the system's default")
        #expect(AudioInputs.resolve(chosen: "InventedHeadset:1", among: [built]) == nil, "unplugged: the default again")
    }

    @Test func listingTheInputsGivesNamedDevicesWithIds() {
        // Whatever this Mac has (possibly none): every entry has a uid and a name, and no uid twice.
        let all = AudioInputs.list()
        let named = all.allSatisfy { !$0.uid.isEmpty && !$0.name.isEmpty }
        #expect(named)
        #expect(Set(all.map(\.uid)).count == all.count)
    }
}
