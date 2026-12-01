import AppKit
import DrommerAgent
import SwiftUI

/// The Studio window for one talk. Menu commands from the register land here and go to the document.
@MainActor
final class TalkWindowController: NSWindowController, NSMenuItemValidation, NSToolbarDelegate {
    private let chips: NSView

    init(document: TalkDocument) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.darkChrome()   // the series' editor is always dark (THEME.md)
        // No title band (the series' shape): the talk's name small at the top left, the chips in a real toolbar so the
        // title band can't eat their presses (the comfort lesson), the content up to the top edge.
        window.titlebarAppearsTransparent = true
        window.toolbarStyle = .unifiedCompact
        let chipsView = hostingView(StudioChips(model: document.model, document: document), .dark)
        chips = chipsView
        window.host(StudioView(model: document.model, document: document), .dark)
        // The list, the canvas and the inspector side by side need about 1000 points; at 780 the inspector was cut off
        // on the right (its tabs, the chat's Send; found in the phase 4 test with a frame saved at the old minimum).
        window.restoreFrame("TalkWindow", minimum: NSSize(width: 1000, height: 560), otherwise: NSSize(width: 1180, height: 760))
        window.tabbingMode = .preferred
        super.init(window: window)
        let toolbar = NSToolbar(identifier: "TalkWindow")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.center()
    }

    // The toolbar: flexible space, then the chips.
    private static let chipsItem = NSToolbarItem.Identifier("chips")
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.flexibleSpace, Self.chipsItem] }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.flexibleSpace, Self.chipsItem] }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard id == Self.chipsItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.view = chips
        item.label = L10n.t("inspector.parts")
        return item
    }

    /// View › Show Sidebar (⌃⌘S) turns the slide list's panel on and off.
    @objc func toggleSidebar(_ sender: Any?) { talkDocument?.model.showSlides.toggle() }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    var talkDocument: TalkDocument? { document as? TalkDocument }

    @objc func performCommand(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        talkDocument?.perform(id)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(performCommand(_:)), let id = item.representedObject as? String, let doc = talkDocument else { return true }
        let a = doc.availability(id)
        item.toolTip = a.reason
        item.state = a.checked ? .on : .off
        return a.enabled
    }
}
