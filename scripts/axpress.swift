// Presses one button, switch or checkbox in the app under test by its exact title, or refuses (in the spirit of the
// series' safemenu). For Drömmer's GUI tests, under the GUI lock:
//
//   swift scripts/axpress.swift --pid 1234 "Present"
//
// Refuses unless: the pid is the frontmost app; exactly one element in that app's windows (sheets and alerts
// included) has that exact title, description or accessibility identifier; it is a button, checkbox, switch or radio button; it is enabled.
// Exit 0 pressed, 3 refused, 2 usage.
import AppKit
import ApplicationServices

let args = CommandLine.arguments
guard args.count == 4, args[1] == "--pid", let pid = Int32(args[2]) else {
    FileHandle.standardError.write(Data("usage: axpress.swift --pid <pid> <exact title>\n".utf8)); exit(2)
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
let pressable: Set<String> = ["AXButton", "AXCheckBox", "AXSwitch", "AXRadioButton"]
var found: [AXUIElement] = []
var seen = 0
func walk(_ e: AXUIElement, depth: Int) {
    seen += 1
    guard depth < 40, seen < 20_000 else { return }
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    let t = attr(e, kAXTitleAttribute) as? String
    let d = attr(e, kAXDescriptionAttribute) as? String
    let i = attr(e, kAXIdentifierAttribute) as? String
    if pressable.contains(role), t == title || d == title || i == title { found.append(e) }
    for child in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(child, depth: depth + 1) }
}
for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, depth: 0) }
guard found.count == 1, let target = found.first else {
    FileHandle.standardError.write(Data("axpress: \(found.count) elements titled \"\(title)\"; nothing pressed\n".utf8)); exit(3)
}
guard (attr(target, kAXEnabledAttribute) as? Bool) ?? true else {
    FileHandle.standardError.write(Data("axpress: \"\(title)\" is disabled; nothing pressed\n".utf8)); exit(3)
}
guard AXUIElementPerformAction(target, kAXPressAction as CFString) == .success else {
    FileHandle.standardError.write(Data("axpress: pressing \"\(title)\" failed\n".utf8)); exit(3)
}
print("pressed \"\(title)\"")
