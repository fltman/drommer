// Sets the size of an app's windows whose title starts with a prefix, through AXSize (no press, no key).
//   axresize <pid> <title prefix> <width> <height>
import AppKit
import ApplicationServices
let a = CommandLine.arguments
guard a.count == 5, let pid = Int32(a[1]), let width = Double(a[3]), let height = Double(a[4]) else {
    print("usage: axresize <pid> <title prefix> <width> <height>"); exit(2)
}
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] where (attr(w, kAXTitleAttribute) as? String ?? "").hasPrefix(a[2]) {
    var size = CGSize(width: width, height: height)
    AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &size)!)
}
