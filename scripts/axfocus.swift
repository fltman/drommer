// axfocus.swift --pid <pid>: prints the focused window's title and the focused element (role, identifier, title or
// description, value), presses nothing. For Drömmer's comfort checks ("the cursor is in the field"), under the GUI lock.
import AppKit
import ApplicationServices

let args = CommandLine.arguments
guard args.count == 3, args[1] == "--pid", let pid = Int32(args[2]) else { print("usage: axfocus.swift --pid <pid>"); exit(2) }
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { print("axfocus: pid \(pid) isn't frontmost"); exit(3) }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
let app = AXUIElementCreateApplication(pid)
let window = attr(app, kAXFocusedWindowAttribute).map { $0 as! AXUIElement }
let title = window.flatMap { attr($0, kAXTitleAttribute) as? String } ?? ""
guard let e = attr(app, kAXFocusedUIElementAttribute).map({ $0 as! AXUIElement }) else { print("focus: window \"\(title)\", no element"); exit(0) }
let role = attr(e, kAXRoleAttribute) as? String ?? ""
let id = attr(e, kAXIdentifierAttribute) as? String ?? ""
let name = (attr(e, kAXTitleAttribute) as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (attr(e, kAXDescriptionAttribute) as? String ?? "")
let value = (attr(e, kAXValueAttribute) as? String).map { String($0.prefix(60)) } ?? ""
print("focus: window \"\(title)\" \(role) id=\"\(id)\" name=\"\(name)\" value=\"\(value)\"")
