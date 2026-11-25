import AppKit

/// Says something to VoiceOver (and other assistive technologies) without moving their focus: a receipt, a reply, a
/// change on the stage the speaker needs to know. Short, localized, and never for every vote or tick.
@MainActor
enum Announce {
    static func say(_ text: String) {
        guard !text.isEmpty else { return }
        NSAccessibility.post(element: NSApp.mainWindow ?? NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
