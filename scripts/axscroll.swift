// Scrolls a list in a window of the app under test, for a frame-rate trace: the vertical scroll bar's value goes
// 0 → 1 → 0 in even steps (AXValue, as VoiceOver would set it). The list is the tallest scroll area in that window
// that has a vertical scroll bar (in Drömmer's talk window, the slide list).
//
//   axscroll --pid 1234 "Big Invented Talk" 120 4      (120 steps each way over 4 seconds)
//
// Each set waits for the app's main thread, so the time a set takes is the main thread's work for that step; the
// mean and worst are printed. Frontmost pid only; presses nothing. Exit 0 done, 3 refused, 2 usage.
import AppKit
import ApplicationServices

let a = CommandLine.arguments
guard a.count == 6, a[1] == "--pid", let pid = Int32(a[2]), let steps = Int(a[4]), steps > 0, let seconds = Double(a[5]) else {
    FileHandle.standardError.write(Data("usage: axscroll --pid <pid> <window title prefix> <steps> <seconds>\n".utf8)); exit(2)
}
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
    FileHandle.standardError.write(Data("axscroll: pid \(pid) isn't the frontmost app; nothing scrolled\n".utf8)); exit(3)
}
let app = AXUIElementCreateApplication(pid)
func attr(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
func height(_ e: AXUIElement) -> Double {
    guard let v = attr(e, kAXSizeAttribute) else { return 0 }
    var s = CGSize.zero; AXValueGetValue(v as! AXValue, .cgSize, &s); return s.height
}
guard let window = (attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? []).first(where: { (attr($0, kAXTitleAttribute) as? String ?? "").hasPrefix(a[3]) }) else {
    FileHandle.standardError.write(Data("axscroll: no window \"\(a[3])…\"\n".utf8)); exit(3)
}
var areas: [(AXUIElement, AXUIElement)] = []
var seen = 0
func walk(_ e: AXUIElement, _ depth: Int) {
    seen += 1
    guard depth < 30, seen < 20_000 else { return }
    if attr(e, kAXRoleAttribute) as? String == "AXScrollArea", let bar = attr(e, kAXVerticalScrollBarAttribute) {
        areas.append((e, bar as! AXUIElement)); return   // a list's rows needn't be walked
    }
    for c in attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] { walk(c, depth + 1) }
}
walk(window, 0)
guard let (area, bar) = areas.max(by: { height($0.0) < height($1.0) }) else {
    FileHandle.standardError.write(Data("axscroll: no scroll area with a vertical scroll bar\n".utf8)); exit(3)
}
var settable: DarwinBoolean = false
AXUIElementIsAttributeSettable(bar, kAXValueAttribute as CFString, &settable)
guard settable.boolValue else { FileHandle.standardError.write(Data("axscroll: the scroll bar's value can't be set\n".utf8)); exit(3) }
print("scroll area \(Int(height(area))) points tall, of \(areas.count) with a vertical bar")
var times: [Double] = []
let pause = UInt32(seconds / Double(2 * steps) * 1e6)
for i in Array(0...steps) + Array((0..<steps).reversed()) {
    let start = ContinuousClock.now
    AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: Double(i) / Double(steps)))
    let d = ContinuousClock.now - start
    times.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
    usleep(pause)
}
let sorted = times.sorted()
print(String(format: "scrolled %d steps: mean %.1f ms, 95th %.1f ms, worst %.1f ms per step", times.count,
             times.reduce(0, +) / Double(times.count), sorted[Int(Double(sorted.count - 1) * 0.95)], sorted.last!))
