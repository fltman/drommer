import Foundation

/// The one AI step a talk window runs at a time (Generate Image, Describe, Translate, captions via Jämmer), with Stop
/// in its footer (COMFORT 7). Each step is itself: two steps doing the same thing are not equal, so a stopped step that
/// ends late can tell that the window has moved on to a newer one (FLASH-AND-STOP-REVIEW S1: it used to clear the
/// newer step's Stop and task, and that step could no longer be stopped).
public struct WindowStep: Equatable, Sendable {
    public let id: UUID
    /// Catalog key of what it is doing.
    public var label: String
    /// A paid step: stopping it after the request left may still be charged (SIBLINGS §2 mayHaveBeenCharged).
    public var paid: Bool

    public init(label: String, paid: Bool) {
        id = UUID()
        self.label = label
        self.paid = paid
    }

    /// What the window's step is once `finished` ends: nothing if it was still the window's step, the newer one if not.
    public static func after(_ finished: WindowStep, current: WindowStep?) -> WindowStep? {
        current == finished ? nil : current
    }
}
