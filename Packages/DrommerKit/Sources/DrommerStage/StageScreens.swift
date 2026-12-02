import Foundation

/// The stage's own screen coming and going during a talk (2026-12-02: a projector cable pulled out mid-talk left the
/// borderless stage, above the menu bar, over the laptop's screen and the presenter window). Screens by their display
/// number (CGDirectDisplayID), which stays the same when the same screen comes back.
public enum StageScreens {
    public enum Change: Equatable, Sendable {
        case none
        /// The screen the stage fills is gone: the stage steps aside into a window behind the presenter's.
        case lost
        /// The screen it was on is back: the stage fills it again.
        case back
    }

    /// `filling`: the screen the stage fills now (nil when it is in a window); `waitingFor`: the one it lost.
    public static func change(filling: UInt32?, waitingFor: UInt32?, screens: [UInt32]) -> Change {
        if let f = filling { return screens.contains(f) ? .none : .lost }
        if let w = waitingFor, screens.contains(w) { return .back }
        return .none
    }
}
