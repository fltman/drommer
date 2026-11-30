// Moves an app's windows whose title starts with a prefix, through AXPosition (no press, no key); prints the frame.
//   axmove <pid> <title prefix> <x> <y>      (screen points, origin top left of the main display; e2e-screens
//   puts its windows on the built-in Retina display this way, so the pictures are sharp)
import AppKit
import ApplicationServices
let a = CommandLine.arguments
guard a.count == 5, let pid = Int32(a[1]), let x = Double(a[3]), let y = Double(a[4]) else { print("usage: axmove <pid> <prefix> <x> <y>"); exit(2) }
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
var moved = 0
for w in attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement] ?? [] where (attr(w, kAXTitleAttribute) as? String ?? "").hasPrefix(a[2]) {
    var p = CGPoint(x: x, y: y)
    AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &p)!)
    var pos = CGPoint.zero, size = CGSize.zero
    if let v = attr(w, kAXPositionAttribute) { AXValueGetValue(v as! AXValue, .cgPoint, &pos) }
    if let v = attr(w, kAXSizeAttribute) { AXValueGetValue(v as! AXValue, .cgSize, &size) }
    print("\(Int(pos.x)) \(Int(pos.y)) \(Int(size.width)) \(Int(size.height))"); moved += 1
}
exit(moved > 0 ? 0 : 1)
