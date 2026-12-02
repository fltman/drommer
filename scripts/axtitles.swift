import ApplicationServices
import Foundation

// axtitles <pid>: prints "menu<TAB>title" for every item of every menu and "button<TAB>title" for every button and
// menu button in the app's windows (sheets included), for scripts/check-title-case.py. Reads only; presses nothing,
// and the app need not be in front. After Glimmer's axread --titles (2026-11-30).
// axtitles --fields <pid>: instead, prints "field<TAB>window<TAB>what it shows" for every text field in the app's
// windows (secure ones included) that has neither a title nor a description: VoiceOver and Voice Control have no name
// for it ("type in Subtitle" can't find it), and axaudit lets it pass (COMFORT 83's second finding: Talk Settings'
// Title, Subtitle and Speaker, 2026-12-02). A secure field's value is never printed. Nothing printed: every field has a name.
var args = CommandLine.arguments
let fields = args.contains("--fields")
args.removeAll { $0 == "--fields" }
guard args.count == 2, let pid = Int32(args[1]) else { print("usage: axtitles [--fields] <pid>"); exit(2) }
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
func unnamed(_ e: AXUIElement, depth: Int, window: String) {
    let role = attr(e, kAXRoleAttribute) as? String ?? ""
    if role == kAXTextFieldRole || role == kAXTextAreaRole {
        let named = [kAXTitleAttribute, kAXDescriptionAttribute].contains { !((attr(e, $0) as? String) ?? "").isEmpty }
        if !named {
            let secure = attr(e, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
            let shows = secure ? "(secure)" : String(((attr(e, kAXValueAttribute) as? String) ?? "").prefix(40))
            let hint = (attr(e, kAXPlaceholderValueAttribute) as? String).map { " placeholder \"\($0)\"" } ?? ""
            print("field\t\(window.isEmpty ? "(untitled window)" : window)\t\"\(shows)\"\(hint)")
        }
    }
    guard depth < 60, let kids = attr(e, kAXChildrenAttribute) as? [AXUIElement] else { return }
    for k in kids { unnamed(k, depth: depth + 1, window: window) }
}
if fields {
    for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { unnamed(w, depth: 0, window: attr(w, kAXTitleAttribute) as? String ?? "") }
    exit(0)
}
if let bar = attr(app, kAXMenuBarAttribute) { walk(bar as! AXUIElement, depth: 0, menu: true) }
for w in attr(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] { walk(w, depth: 0, menu: false) }
