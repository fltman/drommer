import Foundation
import Testing
@testable import DrommerAgent

@MainActor
@Suite struct RegisterTests {
    /// Every object in every schema is closed (SIBLINGS §3 "Okända parametrar vägras").
    @Test func everySchemaIsClosed() {
        func walk(_ j: Any, _ path: String) {
            guard let d = j as? [String: Any] else { return }
            let type = d["type"]
            let isObject = (type as? String) == "object" || ((type as? [String])?.contains("object") ?? false)
            if isObject { #expect(d["additionalProperties"] as? Bool == false, "\(path) is open") }
            for (k, v) in d {
                if let sub = v as? [String: Any] { walk(sub, "\(path).\(k)") }
                if let arr = v as? [Any] { for (i, x) in arr.enumerated() { walk(x, "\(path).\(k)[\(i)]") } }
            }
        }
        for op in AgentRouter.operationsJSON { walk(op["params"]!, op["name"] as! String) }
    }

    @Test func namesAreValidToolNames() {
        let names = (Operations.all + Operations.endpoints).map(\.name)
        #expect(Set(names).count == names.count)
        for n in names { #expect(n.range(of: "^[a-z][a-z0-9_]{0,50}$", options: .regularExpression) != nil, "\(n)") }
        #expect(Operations.all.filter { $0.tier == .core }.count >= 5)
    }

    @Test func theGuideNamesEveryOperation() {
        let g = Guide.text(port: 9004, appVersion: "0.1.0")
        for op in Operations.all { #expect(g.contains("`\(op.name)`"), "\(op.name) is missing from the guide") }
        #expect(g.contains("X-Drommer-Agent"))
    }

    @Test func commandsRunKnownOperationsAndKeepOffSystemShortcuts() {
        var seen: Set<String> = []
        for c in Operations.commands {
            if let op = c.operation { #expect((Operations.all + Operations.endpoints).contains { $0.name == op }, "\(c.id) runs an unknown op") }
            guard let s = Operations.shortcutName(c) else { continue }
            #expect(!Operations.reservedShortcuts.contains(s), "\(c.id) takes the system shortcut \(s)")
            #expect(seen.insert(s).inserted, "\(s) is used twice")
        }
    }

    /// macOS's own keys stay macOS's (⌘G, ⇧⌘G, ⌘E, ⌘J, ⌥⌘D), and a key a view takes by itself (space, the arrows,
    /// ⌫) is never a menu command's without ⌘, ⌥ or ⌃ (Flimmer K2a, the-apps COMFORT 706a66d).
    @Test func menusLeaveMacOSKeysAndViewKeysAlone() {
        for k in ["cmd+g", "cmd+shift+g", "cmd+e", "cmd+j", "cmd+option+d"] { #expect(Operations.reservedShortcuts.contains(k), "\(k) isn't reserved") }
        for c in Operations.commands {
            guard let key = c.key, Operations.viewKeys.contains(key) else { continue }
            #expect(c.modifiers.contains(.command) || c.modifiers.contains(.option) || c.modifiers.contains(.control),
                    "\(c.id) takes a view's own key without ⌘, ⌥ or ⌃")
        }
    }

    /// Help › Agent Access (the splash with the line to copy) and Help › Agent Guide (GET /drommer) are register
    /// commands, as in the siblings; the palette is View › Command Palette… on ⌘K; nothing in the register takes
    /// ⇧⌘C, which is Copy in the splash.
    @Test func helpAndPaletteCommandsAreInTheRegister() {
        let byID = Dictionary(uniqueKeysWithValues: Operations.commands.map { ($0.id, $0) })
        #expect(byID["help.agentAccess"]?.menu == "help")
        #expect(byID["help.agentGuide"]?.menu == "help")
        #expect(byID["help.agentAccess"]?.operation == nil && byID["help.agentGuide"]?.operation == nil)
        #expect(byID["app.palette"].flatMap(Operations.shortcutName) == "cmd+k")
        #expect(byID["app.palette"]?.menu == "view")
        #expect(!Operations.commands.compactMap(Operations.shortcutName).contains("cmd+shift+c"))
        #expect(Set(Operations.commands.map(\.menu)).isSubset(of: ["file", "slide", "play", "view", "window", "help"]))
    }

    /// `site/agents.md` is the guide as the app serves it on 9004. Regenerate: DROMMER_WRITE_GUIDE=1 scripts/test.sh
    @Test func siteGuideIsCurrent() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appending(path: "site/agents.md")
        let guide = Guide.text(port: 9004, appVersion: siteVersion)
        if ProcessInfo.processInfo.environment["DROMMER_WRITE_GUIDE"] == "1" {
            try guide.write(to: url, atomically: true, encoding: .utf8)
        }
        #expect((try? String(contentsOf: url, encoding: .utf8)) == guide, "site/agents.md is out of date: DROMMER_WRITE_GUIDE=1 scripts/test.sh")
    }
}

/// The version in project.yml (MARKETING_VERSION); the test above fails if they drift.
let siteVersion = "0.9.0"

@Suite struct SiblingTests {
    @Test func sameKindOnly() {
        #expect(Siblings.bundleID("glimmer", sameKindAs: "com.brattoo.drommer") == "com.brattoo.glimmer")
        #expect(Siblings.bundleID("glimmer", sameKindAs: "com.brattoo.drommer.debug") == "com.brattoo.glimmer.debug")
        #expect(Siblings.bundleID("flimmer", sameKindAs: "com.brattoo.drommer.debug.guest") == "com.brattoo.flimmer.debug.guest")
    }

    @Test func theNewestVersionWinsThenApplicationsThenTheLatestBuild() {
        let old = Siblings.Candidate(url: URL(fileURLWithPath: "/Applications/Glimmer.app"), version: "9", inApplications: true, built: .distantPast)
        let new = Siblings.Candidate(url: URL(fileURLWithPath: "/tmp/b/Glimmer.app"), version: "10", inApplications: false, built: .distantPast)
        #expect(Siblings.choose([old, new]) == new, "10 is after 9")
        var same = new; same.version = "9"
        #expect(Siblings.choose([same, old]) == old, "at the same version, /Applications")
        var a = same, b = same
        a.built = Date(timeIntervalSince1970: 1); b.built = Date(timeIntervalSince1970: 2); b.url = URL(fileURLWithPath: "/tmp/c/Glimmer.app")
        #expect(Siblings.choose([a, b]) == b, "then the latest build")
        #expect(Siblings.newer("1.2.10", than: "1.2.9") && !Siblings.newer("1.2", than: "1.2.0"))
    }

    /// Flimmer's finding (2026-11-30): in the sandbox another app's Info.plist can't be read. Such a copy is still a
    /// candidate; LaunchServices' default decides, or else /Applications and the latest build, as if the versions were equal.
    @Test func aCopyWhoseInfoPlistCantBeReadIsStillChosen() {
        let apps = Siblings.Candidate(url: URL(fileURLWithPath: "/Applications/Glimmer.app"), version: nil, inApplications: true, built: .distantPast)
        let built = Siblings.Candidate(url: URL(fileURLWithPath: "/tmp/b/Glimmer.app"), version: nil, inApplications: false, built: Date(timeIntervalSince1970: 2))
        #expect(Siblings.choose([built]) == built, "the only copy, unread, is chosen")
        #expect(Siblings.choose([apps, built]) == apps, "no default: /Applications, the versions counted as equal")
        #expect(Siblings.choose([apps, built], launchServicesDefault: URL(fileURLWithPath: "/tmp/b/Glimmer.app/")) == built, "LaunchServices' default")
        var read = apps; read.version = "9"
        #expect(Siblings.choose([read, built], launchServicesDefault: URL(fileURLWithPath: "/tmp/b/Glimmer.app")) == built,
                "one version unread: the default decides, not the one version read")
        var b = built; b.url = URL(fileURLWithPath: "/tmp/c/Glimmer.app"); b.built = Date(timeIntervalSince1970: 3)
        #expect(Siblings.choose([built, b]) == b, "outside /Applications: the latest build")
        let r9 = Siblings.Candidate(url: URL(fileURLWithPath: "/tmp/d/Glimmer.app"), version: "9", inApplications: false, built: .distantPast)
        var r10 = r9; r10.version = "10"; r10.url = URL(fileURLWithPath: "/tmp/e/Glimmer.app")
        #expect(Siblings.choose([r10, r9], launchServicesDefault: r9.url) == r10, "every version read: the default doesn't decide")
    }
}
