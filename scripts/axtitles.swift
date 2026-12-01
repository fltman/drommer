import ApplicationServices
import Foundation

// axtitles <pid>: prints "menu<TAB>title" for every item of every menu and "button<TAB>title" for every button and
// menu button in the app's windows (sheets included), for scripts/check-title-case.py. Reads only; presses nothing,
// and the app need not be in front. After Glimmer's axread --titles (2026-11-30).
let args = CommandLine.arguments
guard args.count == 2, let pid = Int32(args[1]) else { print("usage: axtitles <pid>"); exit(2) }
let app = AXUIElementCreateApplication(pid)
func attr(_ e: AXUIElement, _ name: String) -> AnyObject? {
    var v: AnyObject?
    return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
}
func walk(_ e: AXUIElement, depth: Int, menu: Bool) {
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    // A SwiftUI button says its title as its description.
    let said = [kAXTitleAttribute, kAXDescriptionAttribute].compactMap { attr(e, $0) as? String }.first { !$0.isEmpty }
    if let said {
        if menu, role == kAXMenuItemRole || role == kAXMenuBarItemRole { print("menu\t\(said)") }
        if !menu, role == kAXButtonRole || role == kAXMenuButtonRole || role == kAXPopUpButtonRole && attr(e, kAXTitleAttribute) as? String == said {
            print("button\t\(said)")
        }
        // Not Drömmer's own titles: the Apple menu, the talks opened lately, the system's services.
        if menu, ["Apple", "Open Recent", "Öppna senaste", "Services", "Tjänster"].contains(said) { return }
    }
    guard depth < 60, let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] else { return }
    for k in kids { walk(k, depth: depth + 1, menu: menu) }
}
if let bar = attr(app, kAXMenuBarAttribute) { walk(bar as! AXUIElement, depth: 0, menu: true) }
for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, depth: 0, menu: false) }
