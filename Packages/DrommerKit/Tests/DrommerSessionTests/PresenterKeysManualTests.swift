import Foundation
import Testing
@testable import DrommerSession

/// The manual's "While presenting" table (site/manual/14-keyboard-shortcuts.md) against PresenterKeys, both ways: every
/// key the page names does what it says, and every key PresenterKeys acts on is on the page (2026-12-01, with
/// scripts/check-shortcuts.py, which checks the page's menu shortcuts against the running app). ⌘. is a menu item
/// (Play › Stop Presenting), checked there.
@Suite("The manual's presenter keys are PresenterKeys'")
struct PresenterKeysManualTests {
    static let page = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../../site/manual/14-keyboard-shortcuts.md").standardized

    /// The page's words for a key: its key code, or the character it types.
    static let keys: [String: (code: UInt16, chars: String?)] = [
        "→": (124, nil), "↓": (125, nil), "←": (123, nil), "↑": (126, nil), "space": (49, " "),
        "Page Down": (121, nil), "Page Up": (116, nil), "Esc": (53, nil),
        "H": (4, "h"), "B": (11, "b"), "K": (40, "k"), "T": (17, "t"), "1": (18, "1"),
    ]
    /// The page's words for what a key does.
    static let does: [String: SessionCommand] = [
        "Next step": .next, "Back": .prev, "Hold": .hold, "Black stage": .blackout,
        "Play or pause the film": .video, "Start or stop the timer": .timer, "The easter egg": .glitch,
    ]

    /// The table's rows: the key words in the first cell (two-word names first), what the second says.
    static func rows() throws -> [(keys: [String], does: String)] {
        let text = try String(contentsOf: page, encoding: .utf8)
        guard let section = text.components(separatedBy: "## While presenting").dropFirst().first?.components(separatedBy: "\n## ").first else {
            Issue.record("the page has no “While presenting” section"); return []
        }
        return section.split(separator: "\n").compactMap { line -> ([String], String)? in
            let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard line.hasPrefix("|"), cells.count == 2, cells[0] != "Key", !cells[0].hasPrefix("---") else { return nil }
            var rest = cells[0].replacingOccurrences(of: " or ", with: " ")
            var found: [String] = []
            for name in keys.keys.sorted(by: { $0.count > $1.count }) where rest.contains(name) {
                found.append(name)
                rest = rest.replacingOccurrences(of: name, with: " ")
            }
            rest = rest.replacingOccurrences(of: "⌘.", with: "")
            #expect(rest.trimmingCharacters(in: .whitespaces).isEmpty, "the page names a key this test doesn't know: “\(rest)” in “\(cells[0])”")
            return (found, cells[1])
        }
    }

    /// Esc stops a running easter egg first (2026-12-02); otherwise it ends presenting, and a text field keeps it.
    @Test func escStopsTheEasterEggBeforeItStopsPresenting() {
        #expect(PresenterKeys.stopsGlitch(keyCode: 53, focus: .none, glitchRunning: true))
        #expect(!PresenterKeys.stopsGlitch(keyCode: 53, focus: .none, glitchRunning: false))
        #expect(!PresenterKeys.stopsGlitch(keyCode: 53, focus: .text, glitchRunning: true))
        #expect(!PresenterKeys.stopsGlitch(keyCode: 49, focus: .none, glitchRunning: true))
    }

    @Test("Every key on the page does what the page says")
    func pageToCode() throws {
        let rows = try Self.rows()
        #expect(rows.count >= 8)
        for row in rows {
            for name in row.keys {
                let k = Self.keys[name]!
                if row.does == "Stop presenting" {
                    #expect(PresenterKeys.endsPresenting(keyCode: k.code, focus: .none), "\(name) should stop presenting")
                } else {
                    let expected = try #require(Self.does[row.does], "the page says a key does “\(row.does)”, which this test doesn't know")
                    #expect(PresenterKeys.command(keyCode: k.code, characters: k.chars, focus: .none) == expected, "\(name) should be \(row.does)")
                }
            }
        }
    }

    @Test("Every key PresenterKeys acts on is on the page")
    func codeToPage() throws {
        let named = Set(try Self.rows().flatMap(\.keys))
        // Every key code and typed character a Mac keyboard gives, tried against PresenterKeys.
        for code in UInt16(0)...127 {
            if PresenterKeys.command(keyCode: code, characters: nil, focus: .none) != nil || PresenterKeys.endsPresenting(keyCode: code, focus: .none) {
                #expect(Self.keys.contains { $0.value.code == code && named.contains($0.key) }, "key code \(code) does something while presenting; the page doesn't name it")
            }
        }
        for c in "abcdefghijklmnopqrstuvwxyz0123456789" {
            if PresenterKeys.command(keyCode: 255, characters: String(c), focus: .none) != nil {
                #expect(Self.keys.contains { $0.value.chars == String(c) && named.contains($0.key) }, "“\(c)” does something while presenting; the page doesn't name it")
            }
        }
    }
}
