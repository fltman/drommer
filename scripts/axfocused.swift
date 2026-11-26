// Exit 0 only when an app, brought to the front, is the frontmost app and its focused window's title starts with a
// prefix (a menu item is pressed in another app only then). Activates and reads; presses nothing.
//   axfocused <pid> <title prefix>
import AppKit
import ApplicationServices
guard CommandLine.arguments.count == 3, let pid = Int32(CommandLine.arguments[1]) else { print("usage: axfocused <pid> <title prefix>"); exit(2) }
let prefix = CommandLine.arguments[2]
NSRunningApplication(processIdentifier: pid)?.activate()
Thread.sleep(forTimeInterval: 0.8)
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { exit(1) }
var window: CFTypeRef?, title: CFTypeRef?
AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute as CFString, &window)
guard let w = window else { exit(1) }
AXUIElementCopyAttributeValue(w as! AXUIElement, kAXTitleAttribute as CFString, &title)
exit(((title as? String) ?? "").hasPrefix(prefix) ? 0 : 1)
