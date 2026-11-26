// The frontmost app: "<pid> <name>" (the GUI runs check the app under test is in front before any key; another app,
// or loginwindow when the screen is locked, may hold the focus). Reads only.   frontmost
import AppKit
let a = NSWorkspace.shared.frontmostApplication
print("\(a?.processIdentifier ?? 0) \(a?.localizedName ?? "?")")
