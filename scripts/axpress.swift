// Presses one button, switch or checkbox in the app under test by its exact title, or refuses (in the spirit of the
// series' safemenu). For Drömmer's GUI tests, under the GUI lock:
//
//   swift scripts/axpress.swift --pid 1234 "Present"
//   swift scripts/axpress.swift --pid 1234 --in-menu "2  Two peaks"     (an item of a menu a menu button opened)
//
// Refuses unless: the pid is the frontmost app; exactly one element in that app's windows (sheets and alerts
// included; with --in-menu, only the items of a menu open from a menu button) has that exact title, description or accessibility identifier;
// it is a button, checkbox, switch, radio button, menu button (by its identifier only) or such a menu's item; it is
// enabled.
// Exit 0 pressed, 3 refused, 2 usage.
import AppKit
import ApplicationServices

var args = CommandLine.arguments
// --in-menu: an item of a menu open from a menu button in one of the app's windows, and nothing else.
let inMenu = args.contains("--in-menu")
args.removeAll { $0 == "--in-menu" }
guard args.count == 4, args[1] == "--pid", let pid = Int32(args[2]) else {
    FileHandle.standardError.write(Data("usage: axpress.swift --pid <pid> [--in-menu] <exact title>\n".utf8)); exit(2)
}
let title = args[3]
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
    FileHandle.standardError.write(Data("axpress: pid \(pid) isn't the frontmost app; nothing pressed\n".utf8)); exit(3)
}
let app = AXUIElementCreateApplication(pid)
func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
let pressable: Set<String> = ["AXButton", "AXCheckBox", "AXSwitch", "AXRadioButton", "AXMenuButton"]
// An item of a menu open in a window (a menu button's, 2026-12-01: the presenter's step menu): the app's open popup
// menus are its own children (role AXMenu), never the menu bar, which stays safemenu's.
var inPopup = false
var found: [AXUIElement] = []
var seen = 0
var menusSeen = 0
var itemsSeen: [String] = []
func walk(_ e: AXUIElement, depth: Int) {
    seen += 1
    guard depth < 40, seen < 20_000 else { return }
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    let t = attr(e, kAXTitleAttribute) as? String
    let d = attr(e, kAXDescriptionAttribute) as? String
    let i = attr(e, kAXIdentifierAttribute) as? String
    // The menu bar is safemenu's, never searched here.
    if role == "AXMenuBar" { return }
    let enteredPopup = inMenu && role == "AXMenu" && !inPopup
    if enteredPopup { inPopup = true; menusSeen += 1 }
    defer { if enteredPopup { inPopup = false } }
    // A menu button only by its identifier: by title it would make old titles ambiguous (2026-12-01: "Present" also
    // named the Studio's Present chip, a menu button, and every press of the preflight's Present was refused).
    if inPopup, role == "AXMenuItem", itemsSeen.count < 12 { itemsSeen.append(t ?? "") }
    if role == "AXMenuButton" { if i == title { found.append(e) } }
    else if pressable.contains(role) || (inPopup && role == "AXMenuItem"), t == title || d == title || i == title { found.append(e) }
    for child in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child, depth: depth + 1) }
}
if inMenu {
    // Only menu items inside an open menu, wherever AppKit hangs it (2026-12-02: a SwiftUI menu button's open menu is
    // not among the app's own children; the search goes through everything the app has but its menu bar).
    for c in attr(app, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth: 0) }
    found = found.filter { (attr($0, kAXRoleAttribute) as? String) == "AXMenuItem" }
    if found.isEmpty { FileHandle.standardError.write(Data("axpress: \(menusSeen) open menus seen outside the menu bar; items: \(itemsSeen)\n".utf8)) }
} else {
    for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, depth: 0) }
}
guard found.count == 1, let target = found.first else {
    FileHandle.standardError.write(Data("axpress: \(found.count) elements titled \"\(title)\"; nothing pressed\n".utf8)); exit(3)
}
guard (attr(target, kAXEnabledAttribute) as? Bool) ?? true else {
    FileHandle.standardError.write(Data("axpress: \"\(title)\" is disabled; nothing pressed\n".utf8)); exit(3)
}
// A menu button opens its menu: the press may wait for the menu to close (AX's own timeout), so it isn't judged.
if (attr(target, kAXRoleAttribute) as? String) == "AXMenuButton" {
    AXUIElementSetMessagingTimeout(target, 1)
    _ = AXUIElementPerformAction(target, kAXPressAction as CFString)
    print("pressed \"\(title)\" (its menu)"); exit(0)
}
guard AXUIElementPerformAction(target, kAXPressAction as CFString) == .success else {
    FileHandle.standardError.write(Data("axpress: pressing \"\(title)\" failed\n".utf8)); exit(3)
}
print("pressed \"\(title)\"")
