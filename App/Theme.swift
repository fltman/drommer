import AppKit
import DrommerCore
import SwiftUI

/// Drömmer's look, the series' (the-apps THEME.md, from Glimmer): near-black surfaces, soft borders, and Drömmer's own
/// Nattblå accent. The values are DrommerCore's `ThemeColors`, whose contrast a test holds. The talk window, the
/// presenter window, the library, ⌘K and the splash are always dark; Settings, sheets and alerts follow the system.
/// The stage and the handout keep the talk's own design: this is the app's chrome, not the audience's slides.
enum Theme {
    static func color(_ hex: UInt32) -> Color {
        Color(.sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
    static func nsColor(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    static let background = color(ThemeColors.background)
    static let panel = color(ThemeColors.panel)
    static let raised = color(ThemeColors.raised)
    static let edge = color(ThemeColors.edge)
    static let ink = color(ThemeColors.ink)
    static let muted = color(ThemeColors.muted)
    /// Nattblå for text, icons, borders and selection on dark surfaces (5.7 : 1 on `panel`).
    static let accent = color(ThemeColors.accent)
    /// For filled surfaces with white text: 4.8 : 1, where white on `accent` gives only 3.2 : 1.
    static let accentFill = color(ThemeColors.accentFill)
    /// A field's outline: 3 : 1 against `panel`, where `edge` gives 1.3 : 1.
    static let fieldEdge = color(ThemeColors.muted).opacity(0.6)
    static let backgroundNS = nsColor(ThemeColors.background)
    /// Secondary text, in place of SwiftUI's `.secondary` (2026-12-01, the contrast pass): in light, macOS's own
    /// secondary grey measured #878787 on the sheets' and Settings' near-white, 3.4 : 1, under WCAG's 4.5; here the
    /// series' light grey (6.2 : 1 on white). In dark, the system's secondary label, which passes (the dark run).
    static let secondary = Color(nsColor: NSColor(name: "drommer.secondary") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .secondaryLabelColor
            : NSColor(srgbRed: CGFloat(ThemeColors.secondaryLight >> 16 & 0xff) / 255, green: CGFloat(ThemeColors.secondaryLight >> 8 & 0xff) / 255,
                      blue: CGFloat(ThemeColors.secondaryLight & 0xff) / 255, alpha: 1)
    })
}

extension NSWindow {
    /// One of the always-dark windows: dark appearance and the series' background behind everything.
    func darkChrome() {
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = Theme.backgroundNS
    }
}

/// A sheet follows the system (THEME.md), even on a dark window.
extension NSWindow {
    func followsSystemAppearance() { appearance = NSApp.appearance ?? NSAppearance(named: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) ?? .aqua) }
}

extension View {
    /// A floating chrome surface: the panel colour, a hairline border, a soft shadow.
    func panelSurface(cornerRadius: CGFloat = 12) -> some View {
        background(Theme.panel.opacity(0.96), in: .rect(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Theme.edge, lineWidth: 1))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
    }

    func hoverHighlight(cornerRadius: CGFloat = 6) -> some View { modifier(HoverHighlight(cornerRadius: cornerRadius)) }
}

/// A light veil while the pointer is over a plain-style button or row, so it shows it can be clicked (SIBLINGS
/// "Komfort"). Nothing on a disabled control; it never takes the click.
struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat = 6
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.primary.opacity(hovering && isEnabled ? 0.08 : 0))
                    .allowsHitTesting(false)
            }
            .onHover { hovering = $0 }
    }
}

/// The small labelled buttons in the series' chrome (Glimmer's AI, Tools, Layers; Drömmer's Inspector and Chat, the
/// presenter's transport): off is muted on the panel, on is ink on Nattblå at 35 % with a Nattblå border.
struct ChromeChip: View {
    let title: String
    let systemImage: String?
    var isOn = false
    /// False in a narrow window: the icon only (the name stays as its accessibility label and tooltip).
    var showsTitle = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.callout.weight(.medium)).imageScale(.small) }
                if showsTitle || systemImage == nil { Text(title).font(.callout).lineLimit(1) }
            }
            .foregroundStyle(isOn ? Theme.ink : Theme.muted)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)   // grows with larger text
            .background(isOn ? Theme.accent.opacity(0.35) : Theme.panel.opacity(0.96), in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(isOn ? Theme.accent : Theme.edge, lineWidth: 1))
            .hoverHighlight(cornerRadius: 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Errors, warnings, notices and work in progress, one look across the series (SIBLINGS "Tillstånd i fönstret"): the
/// symbol carries the colour, and VoiceOver hears the kind in words, so colour is never the only signal.
struct StatusLine: View {
    enum Kind { case error, warning, notice, working, success }
    let kind: Kind
    let text: String
    @Environment(\.colorScheme) private var scheme

    init(_ kind: Kind, _ text: String) { self.kind = kind; self.text = text }

    private var symbol: String {
        switch kind {
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .notice: "info.circle"
        case .working: "hourglass"
        case .success: "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        let dark = scheme == .dark
        return switch kind {
        case .error: Theme.color(dark ? ThemeColors.error : ThemeColors.errorLight)
        case .warning: Theme.color(dark ? ThemeColors.warning : ThemeColors.warningLight)
        case .notice, .working: Theme.color(dark ? ThemeColors.notice : ThemeColors.noticeLight)
        case .success: Theme.color(dark ? ThemeColors.success : ThemeColors.successLight)
        }
    }

    private var kindName: String {
        switch kind {
        case .error: L10n.t("status.kindError")
        case .warning: L10n.t("status.kindWarning")
        case .notice, .working: ""
        case .success: L10n.t("status.kindSuccess")
        }
    }

    var body: some View {
        Label { Text(text) } icon: {
            if kind == .working { ProgressView().controlSize(.mini) } else { Image(systemName: symbol).foregroundStyle(tint) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kindName.isEmpty ? text : L10n.f("status.kindLine", kindName, text))
    }
}

/// A section's name in the series' small caps (Glimmer's "BRUSH"): muted, small, spaced.
struct SmallCaps: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(.caption2.weight(.semibold)).kerning(0.6).foregroundStyle(Theme.muted)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}
