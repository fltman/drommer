// Times how long the app under test takes to show a window whose title starts with a prefix, counted from the moment
// this runs a command (opening a talk, say). For Drömmer's performance run, under the GUI lock:
//
//   axwait --pid 1234 "Big Invented Talk" 60 -- /usr/bin/open -a Drommer.app "Big Invented Talk.drommer"
//
// Reads window titles only (accessibility); presses nothing. Refuses if such a window is already open.
// Prints the milliseconds. Exit 0 seen, 3 not seen within the timeout (seconds), 2 usage.
import AppKit
import ApplicationServices

let a = CommandLine.arguments
guard a.count >= 7, a[1] == "--pid", let pid = Int32(a[2]), let timeout = Double(a[4]), a[5] == "--" else {
    FileHandle.standardError.write(Data("usage: axwait --pid <pid> <title prefix> <timeout s> -- <command> [args…]\n".utf8)); exit(2)
}
let prefix = a[3]
let app = AXUIElementCreateApplication(pid)
AXUIElementSetMessagingTimeout(app, 10)
func titles() -> [String] {
    var v: AnyObject?
    guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &v) == .success else { return [] }
    return (v as? [AXUIElement] ?? []).compactMap { w in
        var t: AnyObject?
        return AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &t) == .success ? t as? String : nil
    }
}
if titles().contains(where: { $0.hasPrefix(prefix) }) {
    FileHandle.standardError.write(Data("axwait: a window \"\(prefix)…\" is already open; nothing run\n".utf8)); exit(3)
}
let p = Process()
p.executableURL = URL(fileURLWithPath: a[6])
p.arguments = Array(a.dropFirst(7))
let start = ContinuousClock.now
func ms() -> Double { let d = ContinuousClock.now - start; return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
try p.run()
while ms() < timeout * 1000 {
    if titles().contains(where: { $0.hasPrefix(prefix) }) { print(String(format: "%.0f", ms())); exit(0) }
    usleep(10_000)
}
FileHandle.standardError.write(Data("axwait: no window \"\(prefix)…\" within \(timeout) s\n".utf8)); exit(3)
