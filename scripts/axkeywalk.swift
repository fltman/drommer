// Walks the focused window's key loop the way Tab does and says which controls it never reaches. For Drömmer's
// keyboard pass (scripts/e2e-keyboard.sh), under the GUI lock. Each Tab is the Debug build's own `key-tab` (an
// NSEvent sent inside the app, nothing system-wide); the focus is read through accessibility, as VoiceOver reads it.
//
//   axkeywalk --pid 1234 --base http://127.0.0.1:9004 [--max 90] [--text-and-lists]
//
// --text-and-lists: the Mac's Full Keyboard Access is off, so Tab is owed only text fields and lists (macOS's
// default); the other controls no Tab reached are listed as "needs Full Keyboard Access", not counted.
//
// Prints every stop in order, then every enabled control of the window that no stop reached: one that is a stop, or
// sits inside a stop (a radio button in a focused group, a row in a focused list), or holds one (a field's own
// editor). The title bar's buttons are left out (no Tab reaches them on any Mac), and toolbar items are listed apart:
// their commands are in the menus. Refuses unless the pid is frontmost. Exit 0: a full loop and every control reached;
// 1: a control unreached or no loop; 3: refused; 2: usage.
import AppKit
import ApplicationServices

var args = Array(CommandLine.arguments.dropFirst())
func value(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}
guard let pid = value("--pid").flatMap(Int32.init), let base = value("--base") else {
    FileHandle.standardError.write(Data("usage: axkeywalk --pid <pid> --base <url> [--max n]\n".utf8)); exit(2)
}
let maxSteps = value("--max").flatMap(Int.init) ?? 90
let textAndLists = args.contains("--text-and-lists")
let owedWithout: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXTable", "AXOutline", "AXList"]
guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
    FileHandle.standardError.write(Data("axkeywalk: pid \(pid) isn't the frontmost app; nothing sent\n".utf8)); exit(3)
}

func attr(_ e: AXUIElement, _ n: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
}
func el(_ o: AnyObject?) -> AXUIElement? { o.map { $0 as! AXUIElement } }
func same(_ a: AXUIElement, _ b: AXUIElement) -> Bool { CFEqual(a, b) }
func describe(_ e: AXUIElement) -> String {
    let role = (attr(e, kAXRoleAttribute) as? String ?? "?").replacingOccurrences(of: "AX", with: "")
    let sub = (attr(e, kAXSubroleAttribute) as? String).map { "/" + $0.replacingOccurrences(of: "AX", with: "") } ?? ""
    let id = (attr(e, kAXIdentifierAttribute) as? String).flatMap { $0.isEmpty ? nil : " id=\($0)" } ?? ""
    let name = [kAXTitleAttribute, kAXDescriptionAttribute].lazy.compactMap { attr(e, $0) as? String }.first { !$0.isEmpty } ?? ""
    return "\(role)\(sub) “\(name)”\(id)"
}
func parents(_ e: AXUIElement) -> [AXUIElement] {
    var out: [AXUIElement] = [], cur = el(attr(e, kAXParentAttribute))
    while let c = cur, out.count < 40 { out.append(c); cur = el(attr(c, kAXParentAttribute)) }
    return out
}

let app = AXUIElementCreateApplication(pid)
func focused() -> AXUIElement? { el(attr(app, kAXFocusedUIElementAttribute)) }
func focusedWindow() -> AXUIElement? { el(attr(app, kAXFocusedWindowAttribute)) }
guard let window = focusedWindow() else { print("axkeywalk: no focused window"); exit(1) }
let windowTitle = attr(window, kAXTitleAttribute) as? String ?? ""

func tab() -> Bool {
    var r = URLRequest(url: URL(string: base + "/api/v1/debug/key-tab")!)
    r.httpMethod = "POST"
    r.setValue("1", forHTTPHeaderField: "X-Drommer-Agent")
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.httpBody = Data("{}".utf8)
    let done = DispatchSemaphore(value: 0)
    nonisolated(unsafe) var ok = false
    URLSession.shared.dataTask(with: r) { _, resp, _ in ok = (resp as? HTTPURLResponse)?.statusCode == 200; done.signal() }.resume()
    _ = done.wait(timeout: .now() + 5)
    return ok
}

// The loop: Tab until the first stop comes round again.
var stops: [AXUIElement] = []
var looped = false
let start = focused()
print("window “\(windowTitle)”, focus before: \(start.map(describe) ?? "none")")
for _ in 0..<maxSteps {
    guard tab() else { print("axkeywalk: the key-tab request failed"); exit(1) }
    Thread.sleep(forTimeInterval: 0.15)
    guard let w = focusedWindow(), same(w, window) else { print("axkeywalk: the focus left the window"); break }
    guard let f = focused() else { print("  (no focused element)"); continue }
    if let first = stops.first, same(f, first) { looped = true; break }
    if stops.contains(where: { same($0, f) }) { print("  back to an earlier stop that isn't the first: \(describe(f))"); looped = true; break }
    stops.append(f)
    print("  \(stops.count). \(describe(f))")
}

// The window's controls.
let controlRoles: Set<String> = ["AXButton", "AXRadioButton", "AXTextField", "AXTextArea", "AXPopUpButton", "AXCheckBox",
                                 "AXSlider", "AXIncrementor", "AXLink", "AXComboBox", "AXMenuButton", "AXTable", "AXOutline",
                                 "AXList", "AXDisclosureTriangle", "AXColorWell", "AXDateField"]
let titleBar: Set<String> = ["AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton"]
var controls: [AXUIElement] = [], toolbar: [AXUIElement] = []
func walk(_ e: AXUIElement, inToolbar: Bool, depth: Int) {
    guard depth < 40 else { return }
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    let here = inToolbar || role == "AXToolbar"
    if controlRoles.contains(role), !titleBar.contains(attr(e, kAXSubroleAttribute) as? String ?? ""),
       (attr(e, kAXEnabledAttribute) as? Bool) != false, (attr(e, kAXHiddenAttribute) as? Bool) != true {
        if here { toolbar.append(e) } else { controls.append(e) }
    }
    for k in (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(k, inToolbar: here, depth: depth + 1) }
}
walk(window, inToolbar: false, depth: 0)
let stopParents = stops.map(parents)
func reached(_ c: AXUIElement) -> Bool {
    if stops.contains(where: { same($0, c) }) { return true }
    if stopParents.contains(where: { $0.contains { same($0, c) } }) { return true }   // holds a stop
    let up = parents(c)
    return stops.contains { s in up.contains { same($0, s) } }                       // inside a stop
}
let unreached = controls.filter { !reached($0) }
let owed = { (e: AXUIElement) in !textAndLists || owedWithout.contains(attr(e, kAXRoleAttribute) as? String ?? "") }
let missed = unreached.filter(owed)
let laterOnly = unreached.filter { !owed($0) }
print("stops: \(stops.count)\(looped ? ", a full loop" : ", NO LOOP within \(maxSteps)"); controls: \(controls.count), unreached: \(missed.count)"
      + (textAndLists ? " (text fields and lists; \(laterOnly.count) others need Full Keyboard Access)" : ""))
for m in missed { print("UNREACHED \(describe(m))") }
for m in laterOnly { print("needs Full Keyboard Access: \(describe(m))") }
for t in toolbar { print("toolbar \(describe(t))") }
exit(looped && missed.isEmpty ? 0 : 1)
