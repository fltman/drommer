import AppKit
import DrommerCore
import SwiftUI

/// Drömmer's own chosen row in a list (2026-12-01, Anders: selection in Drömmer's blue, whatever accent the user chose
/// in System Settings). A SwiftUI List on macOS draws its selection with the system accent (the table's
/// selectedContentBackgroundColor), which neither `tint` nor `listItemTint` reaches; e2e-a11y's run with a purple system
/// accent showed the chosen slide purple. So the table under the list draws no selection of its own, and the row draws
/// Drömmer's: Nattblå at `ThemeColors.chosenRowAlpha` on the dark windows (as ⌘K's chosen row), the fill on the light
/// ones. The row keeps its ordinary text colours (no white "selected" text on a faint tint). Should a later SwiftUI host
/// lists without an NSTableView, the system's selection simply stays: the list still shows what is chosen.
struct ChosenRow: ViewModifier {
    let chosen: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .environment(\.backgroundProminence, .standard)
            .background(TableSelectionOff())
            .listRowBackground(
                RoundedRectangle(cornerRadius: 6)
                    .fill(scheme == .dark ? Theme.accent.opacity(chosen ? ThemeColors.chosenRowAlpha : 0)
                                          : Theme.accentFill.opacity(chosen ? ThemeColors.chosenRowAlphaLight : 0))
                    .padding(.horizontal, 6))
    }
}

extension View {
    /// A list row drawn chosen in Drömmer's accent when `chosen` (see ChosenRow).
    func chosenRow(_ chosen: Bool) -> some View { modifier(ChosenRow(chosen: chosen)) }
}

/// Finds the table a list row sits in and turns its own selection drawing off (the row draws Drömmer's). Never takes
/// a click: the row and the table get every event as before.
private struct TableSelectionOff: NSViewRepresentable {
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) { view.apply() }

    final class Finder: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }

        func apply() {
            var view = superview
            while let v = view, !(v is NSTableView) { view = v.superview }
            if let table = view as? NSTableView, table.selectionHighlightStyle != .none { table.selectionHighlightStyle = .none }
        }
    }
}
