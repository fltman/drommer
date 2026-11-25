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
        window.minSize = NSSize(width: 760, height: 480)
        window.contentViewController = NSHostingController(rootView: StudioView(model: document.model, document: document))
        window.setFrameAutosaveName("TalkWindow")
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
