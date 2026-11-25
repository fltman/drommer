import AppKit
import ApplicationServices

// axbuttons.swift --pid <pid>: prints the titles of the buttons in that app's windows (frontmost only), presses nothing.
let args = CommandLine.arguments
guard args.count == 3, args[1] == "--pid", let pid = Int32(args[2]) else { print("usage: axbuttons.swift --pid <pid>"); exit(2) }
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { print("axbuttons: pid \(pid) isn't frontmost"); exit(3) }
let app = AXUIElementCreateApplication(pid)
var titles: [String] = []
func walk(_ e: AXUIElement, depth: Int) {
    guard depth < 12 else { return }
    var role: CFTypeRef?, title: CFTypeRef?, kids: CFTypeRef?
    AXUIElementCopyAttributeValue(e, kAXRoleAttribute as CFString, &role)
    if (role as? String) == kAXButtonRole as String {
        AXUIElementCopyAttributeValue(e, kAXTitleAttribute as CFString, &title)
        if let t = title as? String, !t.isEmpty { titles.append(t) }
    }
    AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &kids)
    for k in (kids as? [AXUIElement]) ?? [] { walk(k, depth: depth + 1) }
}
walk(app, depth: 0)
print("buttons: " + titles.map { "\"\($0)\"" }.joined(separator: ", "))
