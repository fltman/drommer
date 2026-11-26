import Testing
@testable import DrommerAgent

/// "The agent reaches everything the window does": no command without an operation, a route or an accepted reason.
struct CoverageTests {
    static let names = Set((Operations.all + Operations.endpoints).map(\.name)).union(Coverage.otherRoutes)

    @Test func everyRegisterCommandIsReachedOrHasAReason() {
        for c in Operations.commands where !Coverage.knownGaps.contains(c.id) {
            guard let reach = Coverage.commands[c.id] else { Issue.record("\(c.id): no operation, route or reason in Coverage"); continue }
            if case .operation(let name) = reach { #expect(Self.names.contains(name), "\(c.id) points at an operation that doesn't exist: \(name)") }
            // A register command that runs an operation names the same one.
            if let op = c.operation, case .operation(let name) = reach { #expect(op == name, "\(c.id): the register says \(op), Coverage says \(name)") }
        }
        #expect(Set(Coverage.commands.keys).isSubset(of: Set(Operations.commands.map(\.id))), "Coverage lists a command the register doesn't have")
    }

    @Test func everyWindowActionIsReachedOrHasAReason() {
        for (action, reach) in Coverage.windowActions {
            if case .operation(let name) = reach { #expect(Self.names.contains(name), "\(action) points at an operation that doesn't exist: \(name)") }
        }
    }

    /// The window's actions found in the 2026-11-26 pass (every Button, Toggle and Picker in App/) are in the table:
    /// none may quietly fall out of it again.
    @Test func theWindowActionsFoundAreAllListed() {
        for action in ["footer.stop", "captions.stop", "chat.applyOffered", "inspector.version", "inspector.section", "generated.show",
                       "presenter.confirmSuggestion", "presenter.dismissSuggestion", "presenter.backToTalk", "presenter.voiceMode",
                       "presenter.liveAnalysis", "presenter.typedLine", "settings.consent", "splash.showAtLaunch"] {
            #expect(Coverage.windowActions[action] != nil, "\(action) has no operation or reason")
        }
        #expect(Coverage.windowActions["settings.consent"] == .reason(.consent))
        #expect(Coverage.windowActions["generated.removeUnused"] == .reason(.consent))   // SIBLINGS 62e1ddb: paid work is consent and safety
    }

    /// knownGaps may only shrink: today it is empty, and anything listed must still be a real gap.
    @Test func knownGapsOnlyShrink() {
        #expect(Coverage.knownGaps.count <= 0, "knownGaps grew; add the operation or a reason instead")
        for gap in Coverage.knownGaps { #expect(Coverage.commands[gap] == nil, "\(gap) is covered now; take it off knownGaps") }
    }

    /// The guide tells an agent every reason in use, from the same table.
    @Test func theGuideSaysEveryReason() {
        let used = Set((Array(Coverage.commands.values) + Array(Coverage.windowActions.values)).compactMap { r -> Coverage.Reason? in
            if case .reason(let x) = r { return x } else { return nil }
        })
        let guide = Guide.text(port: 9004, appVersion: "0.1.0")
        for r in used { #expect(guide.contains("**\(r.rawValue)**"), "\(r.rawValue) is missing from the guide") }
    }
}
