// Sets one text field's value in the app under test through accessibility and confirms it (as Return would), or
// refuses (in the spirit of the series' safemenu). No synthetic keys. For Drömmer's GUI tests, under the GUI lock:
//
//   swift scripts/axset.swift --pid 1234 inspectorTitle "New title"
//   swift scripts/axset.swift --pid 1234 paletteField "slide" --no-confirm    (typed only: Return would run something)
//
// Refuses unless: the pid is the frontmost app; exactly one text field in its windows has that exact identifier,
// title or description; it takes a value. Exit 0 set, 3 refused, 2 usage.
import AppKit
import ApplicationServices

var args = CommandLine.arguments
let confirm = !args.contains("--no-confirm")
args.removeAll { $0 == "--no-confirm" }
guard args.count == 5, args[1] == "--pid", let pid = Int32(args[2]) else {
    FileHandle.standardError.write(Data("usage: axset.swift --pid <pid> <field> <value> [--no-confirm]\n".utf8)); exit(2)
}
let name = args[3], value = args[4]
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
    FileHandle.standardError.write(Data("axset: pid \(pid) isn't the frontmost app; nothing set\n".utf8)); exit(3)
}
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
}
var found: [AXUIElement] = []
var seen = 0
func walk(_ e: AXUIElement, depth: Int) {
    seen += 1
    guard depth < 40, seen < 20_000 else { return }
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    if ["AXTextField", "AXTextArea"].contains(role),
       [kAXIdentifierAttribute, kAXTitleAttribute, kAXDescriptionAttribute].contains(where: { attr(e, $0) as? String == name }) { found.append(e) }
    for c in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth: depth + 1) }
}
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, depth: 0) }
guard found.count == 1, let field = found.first else {
    FileHandle.standardError.write(Data("axset: \(found.count) text fields named \"\(name)\"; nothing set\n".utf8)); exit(3)
}
var settable: DarwinBoolean = false
guard AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue else {
    FileHandle.standardError.write(Data("axset: \"\(name)\" doesn't take a value; nothing set\n".utf8)); exit(3)
}
AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
guard AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, value as CFString) == .success else {
    FileHandle.standardError.write(Data("axset: setting \"\(name)\" failed\n".utf8)); exit(3)
}
if confirm { AXUIElementPerformAction(field, kAXConfirmAction as CFString) }
print("set \"\(name)\"")
