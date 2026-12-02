import AppKit
import DrommerCore
import SwiftUI
import DrommerStage

/// View › Command Palette… (⌘K, COMFORT 5): every command in the menu bar, found by typing. It reads the menus
/// themselves, so it reaches every command they have, with the same validation and the same reason when one is off,
/// and runs the item exactly as the menu would. The menus are read before the panel takes the keyboard, while the
/// window the person was working in is still the key window; the panel never becomes the main window, so that
/// window's commands still reach it.
@MainActor
enum CommandPalette {
    private static var panel: PalettePanel?

    static func show() {
        if let panel, panel.isVisible { panel.close(); return }
        let items = snapshot()
        let host = NSApp.mainWindow ?? NSApp.keyWindow
        let p = PalettePanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 380), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        p.titlebarAppearsTransparent = true
        p.titleVisibility = .hidden
        p.title = L10n.t("cmd.app.palette")   // not drawn; what VoiceOver and the Window menu call it
        p.darkChrome()
        p.isReleasedWhenClosed = false
        p.isMovableByWindowBackground = true
        p.contentViewController = hostingController(PaletteView(entries: items.map(\.entry)) { id in
            run(items.first { $0.entry.id == id }?.item)
        } close: {
            panel?.close()
        }, .dark)
        if let frame = host?.frame {
            p.setFrameTopLeftPoint(NSPoint(x: frame.midX - 280, y: frame.maxY - 90))
        } else {
            p.center()
        }
        panel = p
        p.makeKeyAndOrderFront(nil)
    }

    /// The omnibar's Return: the command that best matches, if it can run now (the same search as ⌘K).
    static func runBest(_ query: String) -> Bool {
        let items = snapshot()
        guard let best = CommandSearch.rank(query, in: items.map(\.entry), limit: 5).first(where: \.enabled),
              let item = items.first(where: { $0.entry.id == best.id })?.item, let action = item.action else { return false }
        DispatchQueue.main.async { NSApp.sendAction(action, to: item.target, from: item) }
        return true
    }

    private static func run(_ item: NSMenuItem?) {
        panel?.close()
        guard let item, let action = item.action else { return }
        // After the panel is gone, so the command finds the window it was meant for.
        DispatchQueue.main.async { NSApp.sendAction(action, to: item.target, from: item) }
    }

    /// Every leaf of the menu bar that does something, validated as the menu would be now.
    private static func snapshot() -> [(entry: PaletteEntry, item: NSMenuItem)] {
        var out: [(PaletteEntry, NSMenuItem)] = []
        func walk(_ menu: NSMenu, path: [String]) {
            for item in menu.items where !item.isSeparatorItem && !item.isHidden {
                if let sub = item.submenu {
                    if sub !== NSApp.servicesMenu { walk(sub, path: path + [item.title]) }
                    continue
                }
                guard let action = item.action, item.representedObject as? String != "app.palette", !(item.representedObject is NSWindow) else { continue }
                let target = NSApp.target(forAction: action, to: item.target, from: item)
                var enabled = target != nil
                if enabled, let v = target as? NSMenuItemValidation { enabled = v.validateMenuItem(item) }
                else if enabled, let v = target as? NSUserInterfaceValidations { enabled = v.validateUserInterfaceItem(item) }
                let title = item.title
                let m = item.keyEquivalentModifierMask
                let key = PaletteEntry.shortcut(key: item.keyEquivalent, control: m.contains(.control), option: m.contains(.option),
                                                shift: m.contains(.shift), command: m.contains(.command))
                let entry = PaletteEntry(id: out.count, title: title, path: (path + [title]).joined(separator: " › "),
                                         enabled: enabled, reason: enabled ? nil : item.toolTip, shortcut: key)
                out.append((entry, item))
            }
        }
        for top in NSApp.mainMenu?.items ?? [] { if let sub = top.submenu { walk(sub, path: [top.title]) } }
        return out
    }
}

/// Takes the keyboard but never becomes the main window, so the talk window stays the one commands act on.
final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func resignKey() {
        super.resignKey()
        close()   // clicking elsewhere puts it away, as Spotlight does
    }
    override func cancelOperation(_ sender: Any?) { close() }
}

private struct PaletteView: View {
    let entries: [PaletteEntry]
    let run: (Int) -> Void
    let close: () -> Void
    @State private var query = ""
    @State private var chosen = 0
    /// Where the pointer was when it last chose a row: the list scrolling under a still pointer (↑↓) chooses nothing.
    @State private var pointer: CGPoint? = NSEvent.mouseLocation   // a pointer resting where the palette opens chooses nothing
    @FocusState private var focused: Bool

    private var rows: [PaletteEntry] { CommandSearch.rank(query, in: entries, limit: entries.count) }

    var body: some View {
        VStack(spacing: 0) {
            TextField(L10n.t("palette.placeholder"), text: $query).followsAccessibilityValue($query)
                .textFieldStyle(.plain)
                .font(.title2)
                .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 10)
                .focused($focused)
                .accessibilityLabel(L10n.t("palette.fieldLabel"))
                .accessibilityIdentifier("paletteField")
                .onSubmit { runChosen() }
                .onKeyPress(.downArrow) { move(1); return .handled }
                .onKeyPress(.upArrow) { move(-1); return .handled }
                .onKeyPress(.escape) { close(); return .handled }
                .onChange(of: query) { chosen = 0 }
                .onChange(of: chosen) { if rows.indices.contains(chosen) { Announce.say(rows[chosen].title) } }
            Divider()
            let list = rows
            if list.isEmpty {
                Text(L10n.t("palette.none")).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    List(Array(list.enumerated()), id: \.element.id) { i, e in
                        PaletteRowView(entry: e, selected: i == chosen)
                            .id(e.id)
                            .contentShape(Rectangle())
                            .onTapGesture { chosen = i; runChosen() }
                            // COMFORT 21: the pointer moves the highlight, as in Glimmer's palette (↑↓ still do).
                            .onHover { inside in
                                let at = NSEvent.mouseLocation
                                if inside, at != pointer { pointer = at; chosen = i }
                            }
                            // VoiceOver can run a row, and hears which one ↑↓ chose.
                            .accessibilityAddTraits(i == chosen ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { chosen = i; runChosen() }
                            .listRowBackground(i == chosen ? Theme.accent.opacity(ThemeColors.chosenRowAlpha) : Color.clear)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Theme.panel)
                    .onChange(of: chosen) { if list.indices.contains(chosen) { proxy.scrollTo(list[chosen].id) } }
                }
            }
            Text(L10n.t("palette.help")).font(.caption).foregroundStyle(Theme.secondary).padding(8)
        }
        .frame(width: 560, height: 380)
        .onAppear { focused = true }
    }

    private func move(_ by: Int) {
        let n = rows.count
        guard n > 0 else { return }
        chosen = (chosen + by + n) % n
    }

    private func runChosen() {
        let list = rows
        guard list.indices.contains(chosen) else { NSSound.beep(); return }
        let e = list[chosen]
        guard e.enabled else { NSSound.beep(); return }   // the row already says why
        run(e.id)
    }
}

private struct PaletteRowView: View {
    let entry: PaletteEntry
    let selected: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.title).foregroundStyle(entry.enabled ? .primary : Theme.secondary)
                Text(entry.reason ?? entry.path).font(.caption).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer()
            if let key = entry.shortcut { Text(key).font(.callout.monospaced()).foregroundStyle(Theme.secondary) }
        }
        .padding(.vertical, 2)
        .padding(.horizontal, 8)
        // Named by the command alone, as its menu item is; where it lives, or why it is off, and its shortcut are the value.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.title)
        .accessibilityValue([entry.enabled ? nil : L10n.t("palette.unavailable"), entry.reason ?? entry.path, entry.shortcut]
            .compactMap { $0 }.joined(separator: ", "))
    }
}
