import AppKit
import DrommerStage
import SwiftUI

/// A text field that edits a draft and commits it as one named undo step when you press Return or leave the field
/// (COMFORT: a gesture is one step). Esc lets the draft go (COMFORT 43). A draft is committed when the field goes
/// away too, so text you typed survives switching slides (COMFORT 8, 57). A value that changes from elsewhere
/// (undo, an agent) replaces the draft only while you aren't typing in it (COMFORT 58).
struct CommitField: View {
    let label: String
    let value: String
    var prompt: String = ""
    var axis: Axis = .horizontal
    /// A fixed accessibility identifier, for tests and assistive tools.
    var axID: String? = nil
    let commit: (String) -> Void

    @State private var draft: String?
    @FocusState private var focused: Bool
    @Environment(\.stackedFields) private var stackedHere

    /// The label above the text, which runs left to right across the whole width: always for text of several lines
    /// (a grouped form right-aligned it beside its label), and for every field where the view asks (the inspector,
    /// too narrow for a label beside a field: "Speaker notes, one / per line", "Keywords, separate…"; Anders
    /// 2026-11-28). The field keeps its name for VoiceOver; the visible label isn't read twice.
    private var stacked: Bool { axis == .vertical || stackedHere }

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.callout).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                field.labelsHidden().multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            field
        }
    }

    private var field: some View {
        let text = Binding(get: { draft ?? value }, set: { draft = $0 })
        return TextField(label, text: text, prompt: prompt.isEmpty ? nil : Text(prompt), axis: axis).followsAccessibilityValue(text)
            .lineLimit(axis == .vertical ? 2...12 : 1...1)
            .focused($focused)
            .onSubmit { save() }
            .onChange(of: focused) { _, now in if !now { save() } }
            // Escape undoes a change typed here; with none (focusing the field makes a draft equal to the value), it goes
            // on to the sheet, which closes (the keyboard pass, 2026-12-01).
            .onExitCommand { let changed = draft.map { $0 != value } ?? false; draft = nil; if !changed { SheetWindow.escape() } }
            .onDisappear { save() }
            // Its name for VoiceOver and Voice Control: a grouped form draws the label beside the field and gives the
            // field none (e2e-a11y, 2026-12-02: Talk Settings' Title, Subtitle and Speaker were unnamed).
            .accessibilityLabel(label)
            .accessibilityIdentifier(axID ?? "")
    }

    private func save() {
        guard let d = draft else { return }
        draft = nil
        if d != value { commit(d) }
    }
}

extension EnvironmentValues {
    /// Fields show their label above the text (a narrow pane: the inspector).
    @Entry var stackedFields = false
}

/// A list of lines (notes, points) edited as text, one item per line.
struct CommitLines: View {
    let label: String
    let value: [String]
    let commit: ([String]) -> Void

    var body: some View {
        CommitField(label: label, value: value.joined(separator: "\n"), axis: .vertical) { text in
            commit(text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        }
    }
}

/// A web address field: commits only an http or https address (or empty, which clears); otherwise it says why
/// where it happened and keeps what you typed (COMFORT 54, 58).
struct CommitURL: View {
    let label: String
    let value: String
    let commit: (String) -> Void
    @State private var problem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            CommitField(label: label, value: value, prompt: "https://") { text in
                let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty || Self.isWeb(t) { problem = false; commit(t) } else { problem = true; NSSound.beep() }
            }
            if problem {
                Label(L10n.t("field.badURL"), systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Theme.secondary)
            }
        }
    }

    static func isWeb(_ s: String) -> Bool {
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme), u.host?.isEmpty == false else { return false }
        return true
    }
}

/// A whole number typed or stepped with ↑↓ (COMFORT 17): committed on Return or when the field is left, as one step;
/// Esc lets the draft go; a value outside the range is clamped.
struct CommitNumber: View {
    /// What VoiceOver calls the field (it shows no label of its own).
    var label: String = ""
    let value: Int
    let range: ClosedRange<Int>
    let commit: (Int) -> Void
    @State private var draft: String?
    @FocusState private var focused: Bool

    var body: some View {
        let text = Binding(get: { draft ?? String(value) }, set: { draft = $0 })
        return TextField(label, text: text).followsAccessibilityValue(text)
            .labelsHidden()
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($focused)
            .onSubmit { done() }
            .onChange(of: focused) { if !focused { done() } }
            .onExitCommand { let changed = draft.map { $0 != String(value) } ?? false; draft = nil; if !changed { SheetWindow.escape() } }
            .onKeyPress(.upArrow) { step(1); return .handled }
            .onKeyPress(.downArrow) { step(-1); return .handled }
    }

    func step(_ d: Int) {
        let v = min(range.upperBound, max(range.lowerBound, (Int(draft ?? "") ?? value) + d))
        draft = nil
        if v != value { commit(v) }
    }

    func done() {
        guard let d = draft else { return }
        draft = nil
        guard let n = Int(d.trimmingCharacters(in: .whitespaces)) else { NSSound.beep(); return }
        let v = min(range.upperBound, max(range.lowerBound, n))
        if v != value { commit(v) }
    }
}
