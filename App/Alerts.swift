import AppKit

/// Every alert's buttons go through these (the series' lesson: Glimmer's escapeCancels, Jämmer's returnNeverPays;
/// scripts/check-a11y.py refuses a bare Cancel). Esc answers Cancel in every language (AppKit gives Esc only to a
/// button titled with its own English "Cancel", so "Avbryt" got nothing), and a button that deletes, costs or sends
/// something away never takes Return (COMFORT 60): Return then does nothing at all.
extension NSAlert {
    @discardableResult
    func addCancelButton() -> NSButton {
        let b = addButton(withTitle: L10n.t("common.cancel"))
        b.keyEquivalent = "\u{1b}"
        return b
    }

    /// Deletes, costs money, or sends the person's material to a service.
    @discardableResult
    func addRiskyButton(_ title: String, destructive: Bool = false) -> NSButton {
        let b = addButton(withTitle: title)
        b.keyEquivalent = ""
        b.hasDestructiveAction = destructive
        return b
    }
}
