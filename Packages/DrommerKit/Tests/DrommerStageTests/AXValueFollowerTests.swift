import AppKit
import SwiftUI
import Testing
@testable import DrommerStage

/// A text field's binding follows text an assistive app sets as its AXValue (COMFORT 83, `AXValueFollower`). In a
/// window that is never shown: a SwiftUI field in a grouped form, as Settings and Talk Settings build theirs, its text
/// set through the cell's accessibility setter, which is where an AX client's set lands.
@Suite @MainActor struct AXValueFollowerTests {
    final class Box: ObservableObject { @Published var text = "" }

    enum Kind { case plain, vertical, secure }

    struct Row: View {
        @ObservedObject var box: Box
        let kind: Kind
        let follows: Bool
        var body: some View {
            Form {
                LabeledContent("Address") {
                    Group {
                        switch (kind, follows) {
                        case (.plain, true): TextField("Address", text: $box.text).followsAccessibilityValue($box.text)
                        case (.plain, false): TextField("Address", text: $box.text)
                        case (.vertical, true): TextField("Address", text: $box.text, axis: .vertical).followsAccessibilityValue($box.text)
                        case (.vertical, false): TextField("Address", text: $box.text, axis: .vertical)
                        case (.secure, true): SecureField("Address", text: $box.text).followsAccessibilityValue($box.text)
                        case (.secure, false): SecureField("Address", text: $box.text)
                        }
                    }
                    .labelsHidden()
                }
                // Another field below: the follower must find its own.
                TextField("Other", text: .constant("other"))
            }
            .formStyle(.grouped)
        }
    }

    static func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }

    /// The window (kept alive by the caller) and the field's NSTextField. Titled, so the field can be edited.
    static func host(_ box: Box, _ kind: Kind = .plain, follows: Bool) throws -> (NSWindow, NSTextField) {
        let host = NSHostingView(rootView: Row(box: box, kind: kind, follows: follows))
        host.frame = NSRect(x: 0, y: 0, width: 420, height: 160)
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let field = all(host).compactMap { $0 as? NSTextField }.first { $0.isEditable && $0.stringValue != "other" }
        return (window, try #require(field))
    }

    /// One turn of the main queue: what was queued before it has run (no timer waited for).
    static func oneTurn() async { await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } } }

    /// Where an assistive app's AXValue set lands: the field's cell.
    static func setAXValue(_ text: String, of field: NSTextField) throws {
        try #require(field.cell).setAccessibilityValue(text)
    }

    @Test func theDecisionTakesOnlyTheFieldsOwnChange() {
        var follow = TextFieldFollow("")
        #expect(follow.adopt(shown: "", bound: "") == nil)
        #expect(follow.adopt(shown: "https://relay", bound: "") == "https://relay", "set through AX: shown, not bound")
        #expect(follow.adopt(shown: "https://relay", bound: "https://relay") == nil)
        #expect(follow.adopt(shown: "https://relay", bound: "app's own") == nil, "the field didn't change: the app's text stays")
        #expect(follow.adopt(shown: "app's own", bound: "app's own") == nil)
        #expect(follow.adopt(shown: "", bound: "app's own") == "", "emptied through AX")
    }

    @Test func theCellIsTheElementAnAssistiveAppSets() throws {
        let (window, field) = try Self.host(Box(), follows: false)
        defer { window.close() }
        let cell = try #require(field.cell)
        #expect(cell.isAccessibilityElement() && cell.accessibilityRole() == .textField)
        #expect(cell.accessibilityIsAttributeSettable(.value))
        #expect(!field.isAccessibilityElement(), "the control isn't an element: an AX client never reaches its setter")
    }

    @Test(arguments: [Kind.plain, .vertical, .secure])
    func withoutTheFollowerAnAXSetNeverReachesTheBinding(_ kind: Kind) async throws {
        let box = Box()
        let (window, field) = try Self.host(box, kind, follows: false)
        defer { window.close() }
        await Self.oneTurn()
        try Self.setAXValue("https://relay.example.com", of: field)
        #expect(field.stringValue == "https://relay.example.com", "the field shows it")
        try? await Task.sleep(for: .milliseconds(700))
        #expect(box.text == "", "the fault: no field editor, no controlTextDidChange, the binding keeps the old text")
    }

    @Test(arguments: [Kind.plain, .vertical, .secure])
    func withTheFollowerAnAXSetReachesTheBindingOnTheNextTurn(_ kind: Kind) async throws {
        let box = Box()
        let (window, field) = try Self.host(box, kind, follows: true)
        defer { window.close() }
        await Self.oneTurn()   // the follower finds its field
        try Self.setAXValue("https://relay.example.com", of: field)
        await Self.oneTurn()   // no half-second check waited for: Done or Save clicked right after already has it
        #expect(box.text == "https://relay.example.com")
        try Self.setAXValue("", of: field)
        await Self.oneTurn()
        #expect(box.text == "", "cleared through AX: the binding is empty too")
        box.text = "the app's own"
        try? await Task.sleep(for: .milliseconds(100))
        await Self.oneTurn()
        #expect(box.text == "the app's own", "the app's text isn't undone")
    }

    /// While the field is edited, `-[NSCell stringValue]` calls the cell's own setter; an observer asking for `.new`
    /// recursed without end there (Flimmer's crash). Reads of an edited field are safe, typing and the end of
    /// editing still reach the binding, and an AX set after editing does too.
    @Test func anEditedFieldIsReadWithoutRecursion() async throws {
        let box = Box()
        let (window, field) = try Self.host(box, follows: true)
        defer { window.close() }
        await Self.oneTurn()
        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.insertText("Kalmar", replacementRange: NSRange(location: 0, length: 0))
        for _ in 0..<3 {
            #expect(field.stringValue == "Kalmar")
            #expect(field.cell?.stringValue == "Kalmar")
        }
        await Self.oneTurn()
        #expect(box.text == "Kalmar", "typing reaches the binding through the field editor")
        #expect(window.makeFirstResponder(nil))
        await Self.oneTurn()
        #expect(box.text == "Kalmar" && field.stringValue == "Kalmar")
        try Self.setAXValue("Växjö", of: field)
        await Self.oneTurn()
        #expect(box.text == "Växjö")
    }

    @Test func itIsNeverInTheWay() throws {
        let (window, field) = try Self.host(Box(), follows: true)
        defer { window.close() }
        let view = try #require(Self.all(window.contentView!).compactMap { $0 as? AXValueFollowerView }.first)
        #expect(AXValueFollowerView.field(under: view) === field, "its own field, not the other one")
        #expect(view.hitTest(NSPoint(x: 5, y: 5)) == nil, "no clicks")
        #expect(!view.isAccessibilityElement(), "no element of its own")
    }
}
