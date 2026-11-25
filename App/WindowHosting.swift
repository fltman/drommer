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

    /// Restores the window's saved frame, but never smaller than `minimum`: a frame saved while a window had shrunk
    /// (the library at 42×0, found 2026-11-25 in the phase 4 test) would otherwise come back every launch.
    func restoreFrame(_ name: String, minimum: NSSize, otherwise size: NSSize) {
        setFrameAutosaveName(name)
        contentMinSize = minimum
        let content = contentRect(forFrameRect: frame).size
        if content.width < minimum.width || content.height < minimum.height {
            setContentSize(size)
            center()
        }
    }
}
