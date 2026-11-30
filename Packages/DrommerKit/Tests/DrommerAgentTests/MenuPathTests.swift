import Foundation
import Testing
@testable import DrommerAgent

/// The app's texts point to menus ("choose Slide › Add Slide", "Settings › Phone"), in English and Swedish, and so do the
/// manual and the guide. Each text that names a menu bar's menu and an item after it must name an item that is in that
/// menu, in the language it is written in (series COMFORT row 78; Jämmer found a dozen that named a menu as it was
/// before a split). The menus are read from how the app builds them: App/MainMenu.swift's items, the register's
/// commands for each menu it fills, and the Settings window's tabs; their titles come from the string catalogue.
@Suite("The texts name menus that exist")
struct MenuPathTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../../..").standardized

    static func source(_ path: String) throws -> String { try String(contentsOf: repo.appending(path: path), encoding: .utf8) }

    static func matches(_ pattern: String, in text: String) -> [[String]] {
        let re = try! NSRegularExpression(pattern: pattern)
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { m in
            (1..<m.numberOfRanges).map { String(text[Range(m.range(at: $0), in: text)!]) }
        }
    }

    /// Every text of a catalogue entry in one language, plural forms included.
    static func texts(_ node: Any?) -> [String] {
        guard let dict = node as? [String: Any] else { return [] }
        if let unit = dict["stringUnit"] as? [String: Any], let value = unit["value"] as? String { return [value] }
        return dict.values.flatMap { texts($0) }
    }

    @Test("Every \"Menu › Item\" in the catalogue (English and Swedish) and the site (English) names an item of that menu")
    func paths() throws {
        let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appending(path: "App/Localizable.xcstrings"))) as? [String: Any]
        let strings = catalog?["strings"] as? [String: [String: Any]] ?? [:]
        func title(_ key: String, _ lang: String) -> String? {
            Self.texts((strings[key]?["localizations"] as? [String: Any])?[lang]).first
        }

        // The menus as MainMenu builds them: menu key → its items' keys.
        let main = try Self.source("App/MainMenu.swift")
        var menuOf: [String: String] = [:]   // the Swift variable → the menu's key
        for m in Self.matches(#"let (\w+) = submenu\(main, L10n\.t\("(menu\.\w+)"\)\)"#, in: main) { menuOf[m[0]] = m[1] }
        var items: [String: [String]] = [:]
        for m in Self.matches(#"(\w+)\.addItem\(item\("([\w.]+)""#, in: main) {
            if let menu = menuOf[m[0]] { items[menu, default: []].append(m[1]) }
        }
        let filled = Set(Self.matches(#"for c in Operations\.commands where c\.menu == "(\w+)""#, in: main).map { $0[0] })
        for c in Operations.commands {
            #expect(filled.contains(c.menu) && menuOf.values.contains("menu.\(c.menu)"), "\(c.id)'s menu \(c.menu) is built")
            items["menu.\(c.menu)", default: []].append(c.titleKey)
        }
        // The Settings window's tabs, which texts name after the app menu's Settings item.
        let settingsTabs = Self.matches(#"tabItem \{ Label\(L10n\.t\("([\w.]+)"\)"#, in: try Self.source("App/SettingsWindow.swift")).map { $0[0] }
        #expect(menuOf.count >= 7 && settingsTabs.count >= 4, "the menus were read (\(menuOf.count) menus, \(settingsTabs.count) tabs)")

        // Per language: each top's title → the titles of what is in it, without a trailing ellipsis.
        func tops(_ lang: String) -> [String: [String]] {
            func t(_ key: String) -> String { (title(key, lang) ?? key).replacingOccurrences(of: "…", with: "") }
            var out: [String: [String]] = [:]
            for (menu, keys) in items { out[t(menu)] = keys.map(t) }
            out[t("menu.app.settings")] = settingsTabs.map(t)
            return out
        }
        let menus = ["en": tops("en"), "sv": tops("sv")]
        #expect(menus["en"]?["Slide"]?.contains("Add Slide") == true && menus["sv"]?["Inställningar"]?.contains("Mobil") == true,
                "the titles were read")

        // A third level ("Settings › Speech › Download Apple's … Speech Model", "File › Talk Settings… › Look") names a
        // control inside: some short title of the catalogue in that language, a placeholder read as "…".
        let placeholder = try NSRegularExpression(pattern: #"%(\d+\$)?(@|lld|ld|d|\.?\d*f)"#)
        var controls: [String: Set<String>] = ["en": [], "sv": []]
        for entry in strings.values {
            for lang in ["en", "sv"] {
                for text in Self.texts((entry["localizations"] as? [String: Any])?[lang]) where text.count < 60 && !text.contains(" › ") {
                    controls[lang]!.insert(placeholder.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "…"))
                }
            }
        }
        /// The title among `titles` that `text` starts with, as whole words.
        func starts(_ text: Substring, _ titles: some Sequence<String>) -> String? {
            titles.filter { title in
                guard !title.isEmpty, text.hasPrefix(title) else { return false }
                return text.dropFirst(title.count).first.map { !$0.isLetter } ?? true
            }.max { $0.count < $1.count }
        }

        var checked = 0
        func check(_ text: String, _ lang: String, _ place: String) {
            guard text.contains(" › ") else { return }
            for (top, inside) in menus[lang]! {
                var rest = text[...]
                while let r = rest.range(of: top + " › ") {
                    defer { rest = text[r.upperBound...] }
                    let before = text[..<r.lowerBound]
                    // A menu's title as a word of its own ("Settings ›", not "System Settings ›" or "Systeminställningar ›").
                    if let last = before.last, last.isLetter || last == "-" { continue }
                    if before.hasSuffix("System ") { continue }
                    // Not one deeper in a path that starts elsewhere ("File › Talk Settings… › Look"), except Settings
                    // after the app's own menu ("Drömmer › Settings › Phone").
                    if before.hasSuffix("› "), !before.hasSuffix("Drömmer › ") { continue }
                    let after = text[r.upperBound...]
                    checked += 1
                    guard let item = starts(after, inside) else {
                        Issue.record("\(place) (\(lang)): \"\(top) › \(after.prefix(50))\" names nothing in \(top)")
                        continue
                    }
                    var deeper = after.dropFirst(item.count)
                    if deeper.hasPrefix("…") { deeper = deeper.dropFirst() }
                    guard deeper.hasPrefix(" › ") else { continue }
                    deeper = deeper.dropFirst(3)
                    #expect(starts(deeper, controls[lang]!) != nil,
                            "\(place) (\(lang)): \"\(top) › \(item) › \(deeper.prefix(40))\" names nothing the app shows")
                }
            }
        }
        for (key, entry) in strings {
            for lang in ["en", "sv"] {
                for text in Self.texts((entry["localizations"] as? [String: Any])?[lang]) { check(text, lang, key) }
            }
        }
        let site = Self.repo.appending(path: "site")
        var pages = ["faq.md", "agents.md"]
        pages += try FileManager.default.contentsOfDirectory(atPath: site.appending(path: "manual").path)
            .filter { $0.hasSuffix(".md") }.map { "manual/" + $0 }
        for page in pages.sorted() {
            for (n, line) in try String(contentsOf: site.appending(path: page), encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                check(String(line), "en", "site/\(page):\(n + 1)")
            }
        }
        #expect(checked > 40, "the texts' menu paths were found (\(checked))")
    }
}
