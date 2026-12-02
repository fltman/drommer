import AppKit
import SwiftUI
import DrommerStage

/// The editor chat (PLAN §2.10): the conversation, what each turn changed, Stop while it works, and the message field
/// (Return sends, ⇧Return a new line; a message that couldn't be sent stays here).
struct ChatView: View {
    @Bindable var chat: ChatController

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        if chat.turns.isEmpty {
                            Text(L10n.t("chat.empty")).foregroundStyle(Theme.secondary).padding(.top, 20)
                        }
                        ForEach(chat.turns) { t in
                            TurnView(turn: t) { chat.applyOffered(t.id) }.id(t.id)
                        }
                        if chat.running {
                            HStack { ProgressView().controlSize(.small); Text(L10n.t("chat.working")).foregroundStyle(Theme.secondary) }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: chat.turns.count) { if let last = chat.turns.last { proxy.scrollTo(last.id, anchor: .bottom) } }
            }
            if let e = chat.error {
                // An error with its way on (COMFORT 50): the message is back in the field, so Try Again sends it again;
                // a missing key opens Settings.
                HStack {
                    StatusLine(.error, e).font(.caption).accessibilityIdentifier("chatError")
                    Spacer()
                    if chat.errorNeedsKey {
                        Button(L10n.t("ai.openSettings")) { SettingsWindow.show(.services) }.controlSize(.small).accessibilityIdentifier("chatOpenSettings")
                    } else if !chat.running, !chat.draft.isEmpty {
                        Button(L10n.t("ai.tryAgain")) { chat.send() }.controlSize(.small)
                    }
                }
                .padding(.horizontal, 12)
            }
            Divider()
            HStack(alignment: .bottom, spacing: 8) {
                TextField(L10n.t("chat.prompt"), text: $chat.draft, axis: .vertical).followsAccessibilityValue($chat.draft)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .onSubmit { chat.send() }
                    .disabled(chat.running)
                    .accessibilityLabel(L10n.t("chat.fieldLabel"))
                    .accessibilityIdentifier("chatField")
                if chat.running {
                    Button(L10n.t("chat.stop")) { chat.stop() }.help(L10n.t("chat.stopHelp"))
                } else {
                    Button(L10n.t("chat.send")) { chat.send() }
                        .disabled(chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .help(L10n.t("chat.sendHelp"))
                }
            }
            .padding(10)
        }
    }
}

struct TurnView: View {
    let turn: ChatController.Turn
    /// Apply on an answer that came after Stop (its changes wait for the person).
    var apply: () -> Void = {}

    /// Who said it, for VoiceOver (the screen shows it only by colour and side).
    private var roleName: String {
        switch turn.role {
        case .user: L10n.t("chat.you")
        case .assistant: L10n.t("chat.assistant")
        case .app: L10n.t("chat.app")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Who said it is on the group, never on the selectable text (the series' SwiftUI recursion rule).
            Text(turn.text)
                .textSelection(.enabled)
                .padding(8)
                .foregroundStyle(turn.role == .user ? Color.white : Theme.ink)
                .background(RoundedRectangle(cornerRadius: 8).fill(turn.role == .user ? Theme.accentFill : Theme.raised))
                .frame(maxWidth: .infinity, alignment: turn.role == .user ? .trailing : .leading)
            if !turn.done.isEmpty {
                Text(L10n.f("chat.done", turn.done.joined(separator: ", "))).font(.caption).foregroundStyle(Theme.secondary)
            }
            if turn.heldBack > 0 {
                Label(L10n.t("chat.heldBack"), systemImage: "info.circle").font(.caption).foregroundStyle(Theme.secondary)
            }
            if !turn.offered.isEmpty {
                HStack(spacing: 8) {
                    Label(L10n.count("chat.stoppedNotApplied", turn.offered.count), systemImage: "pause.circle").font(.caption).foregroundStyle(Theme.secondary)
                    Button(L10n.t("chat.applyOffered"), action: apply)
                        .controlSize(.small)
                        .help(L10n.t("chat.applyOfferedHelp"))
                        .accessibilityIdentifier("chatApplyOffered")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(roleName)
    }
}
