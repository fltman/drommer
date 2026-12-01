import AppKit

/// Says something to VoiceOver (and other assistive technologies) without moving their focus: a receipt, a reply, a
/// change on the stage the speaker needs to know. Short, localized, and never for every vote or tick.
@MainActor
enum Announce {
    #if DEBUG
    /// What was said last (the Debug build's `announced`, for the GUI passes): VoiceOver's own speech can't be read.
    static var DrommerTestLast = ""
    #endif

    static func say(_ text: String) {
        guard !text.isEmpty else { return }
        #if DEBUG
        DrommerTestLast = text
        #endif
        NSAccessibility.post(element: NSApp.mainWindow ?? NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
