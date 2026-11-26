import AppKit
import DrommerAgent
import DrommerCore
import SwiftUI

/// Shown at launch, and under Help › Agent Access: the line to hand to an AI agent so it learns Drömmer's local API
/// (the series' splash, as Jämmer's). Copy with ⇧⌘C; Close is the default button; Esc closes.
struct AgentSplashView: View {
    static let showAtLaunchKey = "agent.splashAtLaunch"
    let dismiss: () -> Void
    @State private var server = AgentServer.shared
    @State private var captions = FilmCaptions.shared
    @State private var copied = false
    @AppStorage(Self.showAtLaunchKey) private var showAtLaunch = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                    // The light behind the icon breathes; the icon stands still.
                    .background(PulsingGlow().frame(width: 132, height: 132).allowsHitTesting(false))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: MainMenu.appName).font(.largeTitle.bold())
                        .shadow(color: SplashTheme.neon.opacity(0.6), radius: 10)
                    Text(L10n.t("splash.tagline")).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("splash.heading")).font(.headline)
                Text(L10n.t("splash.text"))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                // A job Drömmer is waiting on in a sibling (Jämmer transcribing a film), with Stop.
                if captions.working != nil {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text(L10n.t("captions.working")).font(.callout)
                        Button { captions.stop() } label: { Image(systemName: "stop.circle.fill") }
                            .buttonStyle(.plain)
                            .hoverHighlight()
                            .foregroundStyle(.secondary)
                            .help(L10n.t("splash.stopJob"))
                            .accessibilityLabel(L10n.t("splash.stopJob"))
                    }
                }
                if let prompt = server.agentPrompt {
                    HStack(alignment: .top, spacing: 8) {
                        // The name is on the group around the text, never on the selectable text itself: selectable
                        // text with a label of its own sends SwiftUI into endless recursion as soon as an assistive
                        // technology reads it (found in Glimmer and Flimmer, 2026-11-16).
                        Group {
                            Text(verbatim: prompt)
                                .font(.system(.callout, design: .monospaced))
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.white.opacity(0.05), in: .rect(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(SplashTheme.neon.opacity(0.8)))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: L10n.f("splash.ax", prompt)))
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(prompt, forType: .string)
                            copied = true
                            Announce.say(L10n.t("splash.copied"))
                            Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                        } label: {
                            Label(copied ? L10n.t("splash.copied") : L10n.t("splash.copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                                .frame(minWidth: 70)
                        }
                        // The secondary button: only Close, the default, is filled.
                        .buttonStyle(OutlineButtonStyle())
                        .keyboardShortcut("c", modifiers: [.command, .shift])
                    }
                } else if server.failed {
                    StatusLine(.error, L10n.t("agents.failed"))
                } else {
                    HStack { ProgressView().controlSize(.small); Text(L10n.t("agents.starting")).foregroundStyle(.secondary) }
                        .accessibilityElement(children: .combine)
                }
            }
            HStack {
                Toggle(L10n.t("splash.showAtLaunch"), isOn: $showAtLaunch)
                Spacer()
                Button(L10n.t("splash.close")) { dismiss() }
                    .buttonStyle(NeonButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 580)
        .background(SplashTheme.ink)
        .tint(SplashTheme.neon)
        .environment(\.colorScheme, .dark)
    }
}

/// The splash on the series' tokens (Theme): Nattblå for the glow, the frame and the name's light; the fill with white
/// text for its buttons (4.8 : 1; white on Nattblå itself would be 3.2 : 1).
enum SplashTheme {
    static let neonNS = Theme.nsColor(ThemeColors.accent)
    static let inkNS = Theme.backgroundNS
    static let neon = Theme.accent
    static let ink = Theme.background
}

/// A filled accent button with white text, the series' prominent button.
struct NeonButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.accentFill.opacity(configuration.isPressed ? 0.8 : 1), in: .rect(cornerRadius: 7))
            .contentShape(.rect(cornerRadius: 7))
            .hoverHighlight(cornerRadius: 7)   // COMFORT 21: it lights up under the pointer
    }
}

/// The secondary button beside it: Nattblå text in a Nattblå frame, so only the default one is filled.
struct OutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.panel.opacity(configuration.isPressed ? 0.6 : 1), in: .rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.accent, lineWidth: 1))
            .contentShape(.rect(cornerRadius: 7))
            .hoverHighlight(cornerRadius: 7)   // COMFORT 21: it lights up under the pointer
    }
}

/// The soft light behind the icon, breathing slowly (the series' look). A Core Animation layer the window server
/// runs by itself; it breathes only while it can be seen and the app is active, never while a talk is presented,
/// and never with Reduce Motion on (then it stands still at its normal strength).
struct PulsingGlow: NSViewRepresentable {
    func makeNSView(context: Context) -> GlowView { GlowView() }
    func updateNSView(_ view: GlowView, context: Context) {}

    final class GlowView: NSView {
        private let glow = CAGradientLayer()
        private var observers: [NSObjectProtocol] = []
        private var breathing = false

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            let c = SplashTheme.neonNS
            glow.type = .radial
            glow.colors = [c.withAlphaComponent(0.55).cgColor, c.withAlphaComponent(0.18).cgColor, c.withAlphaComponent(0).cgColor]
            glow.locations = [0, 0.55, 1]
            glow.startPoint = CGPoint(x: 0.5, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 1)
            glow.opacity = 0.8
            layer?.addSublayer(glow)
            setAccessibilityElement(false)
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            glow.frame = bounds
            CATransaction.commit()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            for o in observers { NotificationCenter.default.removeObserver(o); NSWorkspace.shared.notificationCenter.removeObserver(o) }
            observers = []
            guard let window else { stop(); return }
            // Sendable: the notifications come on the main queue, and the closure says so (assumeIsolated).
            let again: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.decide() } }
            let center = NotificationCenter.default
            observers = [
                center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main, using: again),
                center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: again),
                center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main, using: again),
                NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main, using: again),
            ]
            decide()
        }

        private func decide() {
            let seen = window.map { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
            let wanted = seen && NSApp.isActive && !PresentationController.shared.isPresenting && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            wanted ? start() : stop()
        }

        private func start() {
            guard !breathing else { return }
            breathing = true
            func breath(_ key: String, from: Double, to: Double) -> CABasicAnimation {
                let a = CABasicAnimation(keyPath: key)
                a.fromValue = from
                a.toValue = to
                a.duration = 2
                a.autoreverses = true
                a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                return a
            }
            glow.add(breath("opacity", from: 0.6, to: 1), forKey: "breath.opacity")
            glow.add(breath("transform.scale", from: 0.94, to: 1), forKey: "breath.scale")
        }

        private func stop() {
            guard breathing else { return }
            breathing = false
            glow.removeAllAnimations()
            glow.opacity = 0.8
        }
    }
}

/// Closes on Esc like a sheet.
private final class SplashPanel: NSPanel {
    var onCancel: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

@MainActor
enum AgentSplash {
    private static var window: NSWindow?

    /// At launch, unless the person turned it off (on by default).
    static func showAtLaunch() {
        let d = UserDefaults.standard
        if d.object(forKey: AgentSplashView.showAtLaunchKey) == nil || d.bool(forKey: AgentSplashView.showAtLaunchKey) { show() }
    }

    static func show() {
        if let window { window.makeKeyAndOrderFront(nil); return }
        let w = SplashPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        // Not drawn, but what the window is called to VoiceOver and in the Window menu.
        w.title = L10n.t("splash.windowTitle")
        w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = SplashTheme.inkNS
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.onCancel = { AgentSplash.close() }
        w.contentView = NSHostingView(rootView: AgentSplashView { AgentSplash.close() })
        w.setContentSize(w.contentView!.fittingSize)
        w.center()
        w.makeKeyAndOrderFront(nil)
        window = w
    }

    static func close() {
        window?.close()
        window = nil
    }

    /// Help › Agent Guide: the guide this copy of Drömmer serves, in the browser.
    static func openGuide() {
        guard let port = AgentServer.shared.port, let url = URL(string: "http://127.0.0.1:\(port)\(AgentAPI.guidePath)") else { NSSound.beep(); return }
        NSWorkspace.shared.open(url)
    }
}
