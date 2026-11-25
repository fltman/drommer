import Foundation

/// One command as the palette (⌘K, COMFORT 5) finds it: a leaf of the menu bar, so it reaches every command the
/// menus have, with the same validation and the same reason when it is off.
public struct PaletteEntry: Sendable, Equatable {
    /// Stable within one opening of the palette (the item's place in the menus).
    public var id: Int
    public var title: String
    /// Where it lives, "Slide › Add Slide", so a command is learnt where it is in the menus.
    public var path: String
    public var enabled: Bool
    /// Why it is off now, when the menus say.
    public var reason: String?
    /// Its key, as the menu shows it ("⇧⌘N"), so the palette teaches it.
    public var shortcut: String?

    public init(id: Int, title: String, path: String, enabled: Bool, reason: String? = nil, shortcut: String? = nil) {
        self.id = id
        self.title = title
        self.path = path
        self.enabled = enabled
        self.reason = reason
        self.shortcut = shortcut
    }

    /// A menu key as the menus draw it: ⌃⌥⇧⌘ in that order, then the key ("⌫", arrows, or the letter in capitals).
    public static func shortcut(key: String, control: Bool, option: Bool, shift: Bool, command: Bool) -> String? {
        guard !key.isEmpty else { return nil }
        let named: [String: String] = ["\u{8}": "⌫", "\u{7F}": "⌫", "\u{F700}": "↑", "\u{F701}": "↓", "\u{F702}": "←", "\u{F703}": "→", "\r": "↩", "\u{1B}": "⎋", " ": "Space"]
        // An upper-case key equivalent means Shift, as AppKit reads it.
        let impliedShift = key.count == 1 && key != key.lowercased()
        return (control ? "⌃" : "") + (option ? "⌥" : "") + (shift || impliedShift ? "⇧" : "") + (command ? "⌘" : "") + (named[key] ?? key.uppercased())
    }
}

public enum CommandSearch {
    /// Commands for a query, best first: a match in the title counts double, the menu's name counts too ("slide"
    /// lists the Slide menu); typos and accents are forgiven (`Search`). Among equals, a command that can run now
    /// comes first, then menu order. An empty query lists everything in menu order.
    public static func rank(_ query: String, in entries: [PaletteEntry], limit: Int = 12) -> [PaletteEntry] {
        guard !Search.words(query).isEmpty else { return Array(entries.prefix(limit)) }
        let scored = entries.enumerated().compactMap { i, e -> (Int, Int, PaletteEntry)? in
            let s = 2 * Search.score(query: query, in: e.title) + Search.score(query: query, in: e.path)
            return s > 0 ? (s, i, e) : nil
        }
        return scored.sorted { a, b in
            if a.0 != b.0 { return a.0 > b.0 }
            if a.2.enabled != b.2.enabled { return a.2.enabled }
            return a.1 < b.1
        }.prefix(limit).map(\.2)
    }
}
