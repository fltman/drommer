import AppKit
import DrommerAgent
import SwiftUI

/// The Studio window for one talk. Menu commands from the register land here and go to the document.
@MainActor
final class TalkWindowController: NSWindowController, NSMenuItemValidation {
    init(document: TalkDocument) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 760),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.darkChrome()   // the series' editor is always dark (THEME.md)
        window.host(StudioView(model: document.model, document: document))
        // The list, the canvas and the inspector side by side need about 1000 points; at 780 the inspector was cut off
        // on the right (its tabs, the chat's Send; found in the phase 4 test with a frame saved at the old minimum).
        window.restoreFrame("TalkWindow", minimum: NSSize(width: 1000, height: 560), otherwise: NSSize(width: 1180, height: 760))
        window.tabbingMode = .preferred
        super.init(window: window)
        window.center()
    }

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
