// The value of the one text field with an accessibility identifier, in an app's windows ("(n fields)" when there
// isn't exactly one). Reads only.   axvalue <pid> <identifier>
import AppKit
import ApplicationServices
guard CommandLine.arguments.count == 3, let pid = Int32(CommandLine.arguments[1]) else { print("usage: axvalue <pid> <identifier>"); exit(2) }
let id = CommandLine.arguments[2]
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
var found: [String] = []
func walk(_ e: AXUIElement, _ d: Int) {
    guard d < 30 else { return }
    if attr(e, kAXIdentifierAttribute) as? String == id, let v = attr(e, kAXValueAttribute) as? String { found.append(v) }
    for k in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(k, d + 1) }
}
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, 0) }
print(found.count == 1 ? found[0] : "(\(found.count) fields)")
