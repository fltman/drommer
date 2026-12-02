/// The presenter's keys (presenter-2: arrows and Space move, H holds, B blacks out, K plays or pauses the film, T the
/// timer, 1 the easter egg; a clicker sends Page Down/Up or the arrows), and when a focused control keeps its key
/// instead: Space presses a focused button (Full Keyboard Access, VoiceOver), the arrows move a focused segmented
/// control or slider, a text field keeps every key. Page Down/Up always move the talk, so a clicker always works.
public enum PresenterKeys {
    public enum Focus: Sendable { case none, text, button, adjustable }

    public static func command(keyCode: UInt16, characters: String?, focus: Focus) -> SessionCommand? {
        if focus == .text { return nil }
        switch keyCode {
        case 121: return .next                                   // Page Down
        case 116: return .prev                                   // Page Up
        case 49: return focus == .button ? nil : .next           // Space
        case 124, 125: return focus == .adjustable ? nil : .next // →, ↓
        case 123, 126: return focus == .adjustable ? nil : .prev // ←, ↑
        default: break
        }
        switch characters?.lowercased() {
        case "h": return .hold
        case "b": return .blackout
        case "1": return .glitch
        case "k": return .video
        case "t": return .timer
        default: return nil
        }
    }

    /// Esc ends presenting, as in Keynote, from the presenter's window or the stage (Anders 2026-11-28: with the stage
    /// filling his second screen there was no way out but Force Quit). A text field keeps its Esc.
    public static func endsPresenting(keyCode: UInt16, focus: Focus) -> Bool { keyCode == 53 && focus != .text }

    /// While the easter egg runs, Esc stops the egg instead (presenter-2's "Avbryt påskägget (Esc)", 2026-12-02); the
    /// next Esc ends presenting as before.
    public static func stopsGlitch(keyCode: UInt16, focus: Focus, glitchRunning: Bool) -> Bool {
        glitchRunning && endsPresenting(keyCode: keyCode, focus: focus)
    }

    /// A held key gives one step, not the system's key repeat (12–30 a second): Next, Back and Black change the whole
    /// picture, and the audience must never see it change more than three times a second (FLASH-AND-STOP-REVIEW F1;
    /// the stage's pacer covers the phone, a clicker and agents). The repeats are taken and dropped, not passed on.
    public static func ignoresRepeat(_ command: SessionCommand) -> Bool {
        switch command {
        case .next, .prev, .blackout: true
        default: false
        }
    }
}
