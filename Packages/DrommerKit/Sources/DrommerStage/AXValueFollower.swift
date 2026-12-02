import AppKit
import SwiftUI

// A TEXT FIELD'S BINDING FOLLOWS A VALUE SET THROUGH ACCESSIBILITY (COMFORT 83; Flimmer's fix, spark-native 861b7ff).
//
// Voice Control and other assistive apps write a text field's text by setting its AXValue. A SwiftUI `TextField` on
// macOS is an NSTextField whose CELL (`_SystemTextFieldCell`) is the accessibility element; an AX set comes to the
// cell's `setAccessibilityValue(_:)`, which sets the cell's string. No field editor is involved, so the field's
// delegate (SwiftUI's coordinator) never gets `controlTextDidChange(_:)`, the one place it writes the binding while
// text changes: the field shows the new text and the binding keeps the old one. In Drömmer (measured 2026-12-02):
// Settings › Relay's address set through AX showed empty and Test Connection stayed on; Talk Settings' Subtitle set
// through AX and Done saved the old subtitle. Typing works because keys go through the field editor.
//
// `.followsAccessibilityValue($text)` puts a view without size or accessibility behind the field. It finds the field
// (the editable NSTextField under the same frame) and, while the field isn't being edited, passes on a change the
// field made by itself the way typing does: it calls the delegate's `controlTextDidChange(_:)`, and writes the
// binding itself only if the delegate didn't. It looks on the next turn of the main queue after the cell's
// `stringValue` changes (an AX set: before a Save clicked straight after) or the control's does, and otherwise every
// half second while the window is on screen. `TextFieldFollow` makes the decision from the strings alone and never
// fights the binding: text the app put into the binding isn't undone, and nothing is taken while you type.
// Every text field in App/ has it (scripts/check-ax-follow.py).

/// The decision: what the binding must take from the field, or nothing.
public struct TextFieldFollow: Equatable, Sendable {
    /// What the field showed at the last look.
    public private(set) var lastSeen: String

    public init(_ shown: String = "") { lastSeen = shown }

    /// The field shows `shown`, the binding holds `bound`. Only the field's own change is taken: it shows something
    /// other than at the last look, and other than the binding. New text in the binding that the field doesn't show
    /// yet is the app's, and is left alone.
    public mutating func adopt(shown: String, bound: String) -> String? {
        defer { lastSeen = shown }
        guard shown != lastSeen, shown != bound else { return nil }
        return shown
    }
}

public extension View {
    /// The binding follows text that an assistive app sets as the field's AXValue (see above). On the field itself.
    func followsAccessibilityValue(_ text: Binding<String>) -> some View {
        background(AXValueFollower(text: text))
    }
}

/// The view behind the field. Public for its tests.
public struct AXValueFollower: NSViewRepresentable {
    @Binding public var text: String

    public init(text: Binding<String>) { _text = text }

    public func makeNSView(context: Context) -> AXValueFollowerView {
        let view = AXValueFollowerView()
        view.read = { text }
        view.write = { text = $0 }
        return view
    }

    public func updateNSView(_ view: AXValueFollowerView, context: Context) {
        view.read = { text }
        view.write = { text = $0 }
    }
}

public final class AXValueFollowerView: NSView {
    var read: () -> String = { "" }
    var write: (String) -> Void = { _ in }
    private var follow = TextFieldFollow()
    private weak var field: NSTextField?
    private var observations: [NSKeyValueObservation] = []
    private var timer: Timer?
    /// How often the field is looked at while the window is on screen.
    public static let interval: TimeInterval = 0.5

    public override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    // Never in the way: no clicks, no accessibility element of its own.
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }
    public override func isAccessibilityElement() -> Bool { false }

    public override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate(); timer = nil
        observations = []; field = nil
        guard window != nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        // Found as soon as the field is laid out, so that text set right away counts as a change.
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { _ = self?.check() } }
    }

    /// One look: finds the field if it isn't known yet, and takes the field's own change, if any. Returns what the
    /// binding was given (for the tests).
    @discardableResult
    public func check() -> String? {
        guard let field = field ?? attach() else { return nil }
        // While the field is edited, its editor tells the binding itself (and an input method may be composing):
        // nothing is taken then, and what it shows is looked at again afterwards.
        if field.currentEditor() != nil {
            _ = follow.adopt(shown: read(), bound: read())
            return nil
        }
        guard let taken = follow.adopt(shown: field.stringValue, bound: read()) else { return nil }
        field.delegate?.controlTextDidChange?(Notification(name: NSControl.textDidChangeNotification, object: field))
        if read() != taken { write(taken) }
        return taken
    }

    private func attach() -> NSTextField? {
        guard let found = Self.field(under: self) else { return nil }
        field = found
        follow = TextFieldFollow(found.stringValue)
        observations = [found.observe(\.stringValue, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { _ = self?.check() } }
        }]
        // The cell is observed WITHOUT asking for values ([], never .new): while the field is edited,
        // `-[NSCell stringValue]` brings the cell up to date from the field editor by calling its own setter, so an
        // observer that asks for the new value reads `stringValue` inside its own change and sets it again, without
        // end (Flimmer's guest crashed on a stack overflow this way). A change while the field is edited is the field
        // editor's, which tells the binding itself, so nothing is queued for it.
        if let cell = found.cell {
            let me = Weak(self)
            observations.append(cell.observe(\.stringValue, options: []) { _, _ in
                let look: @MainActor @Sendable () -> Void = {
                    guard let view = me.view, view.field?.currentEditor() == nil else { return }
                    DispatchQueue.main.async { MainActor.assumeIsolated { _ = me.view?.check() } }
                }
                // AppKit sets it on the main thread; from any other, by way of the main actor.
                if Thread.isMainThread { MainActor.assumeIsolated(look) } else { Task { @MainActor in look() } }
            })
        }
        return found
    }

    /// The follower as a key-value observer's closure may hold it (read only on the main actor).
    private final class Weak: @unchecked Sendable {
        weak var view: AXValueFollowerView?
        init(_ view: AXValueFollowerView) { self.view = view }
    }

    /// The editable text field under the same frame as `view`: of the nearest ancestor that holds any, the one that
    /// covers most of `view` (never one inside `view`).
    public static func field(under view: NSView) -> NSTextField? {
        let frame = view.convert(view.bounds, to: nil)
        var ancestor = view.superview
        while let current = ancestor {
            var best: NSTextField?
            var bestArea: CGFloat = 0
            for field in textFields(in: current) where field.isEditable && !field.isDescendant(of: view) {
                let overlap = field.convert(field.bounds, to: nil).intersection(frame)
                guard !overlap.isNull else { continue }
                let area = overlap.width * overlap.height
                if area > bestArea { best = field; bestArea = area }
            }
            if let best { return best }
            ancestor = current.superview
        }
        return nil
    }

    private static func textFields(in view: NSView) -> [NSTextField] {
        view.subviews.flatMap { sub -> [NSTextField] in
            (sub as? NSTextField).map { [$0] + textFields(in: sub) } ?? textFields(in: sub)
        }
    }
}
