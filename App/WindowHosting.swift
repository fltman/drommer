import AppKit
import SwiftUI

extension NSWindow {
    /// Hosts a SwiftUI view in a window whose size the window decides, never the content: a view that fills what it
    /// gets (a list, a split view, the stage) has no size of its own, and an NSHostingController would otherwise shrink
    /// the window to almost nothing (found 2026-11-25: the stage in rehearsal mode and the library window).
    func host<V: View>(_ view: V) {
        let frame = self.frame
        let hosting = NSHostingController(rootView: view)
        hosting.sizingOptions = []
        contentViewController = hosting
        setFrame(frame, display: false)
    }
}
