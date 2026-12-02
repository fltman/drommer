import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerSession
import DrommerStage
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// The Studio (PLAN §2.10), in the series' shape (the-apps THEME.md, as Glimmer and Jämmer): the slide is the hero on
/// the dark background, the slide list and the inspector float over it as panels the toolbar's chips turn on and off,
/// the assistant takes the inspector's place on the right, the omnibar sits under the slide, and the readouts run in a
/// slim monospaced band at the bottom.
struct StudioView: View {
    @Bindable var model: TalkModel
    let document: TalkDocument
    @State private var player = StagePlayer()

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                if model.showSlides {
                    // A real List (reorder, drag and drop, VoiceOver's list navigation), drawn as a floating panel.
                    SlideList(model: model, document: document)
                        .frame(width: 250)
                        .frame(maxHeight: .infinity)
                        .panelSurface()
                }
                VStack(spacing: 10) {
                    if let id = model.selection, let content = model.talk.content(of: id) {
                        Canvas(content: content, id: id, talk: model.talk, document: document, player: player)
                    } else {
                        EmptyState(text: L10n.t(model.talk.slides.isEmpty ? "studio.empty" : (model.selected.count > 1 ? "studio.manySelected" : "studio.noSelection")))
                            .mediaDrop(document, as: .newSlides)
                    }
                    Omnibar(model: model, document: document)
                        .frame(maxWidth: 760)
                        .padding(.bottom, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if model.showChat {
                    AssistantColumn(chat: document.chat)
                        .frame(width: 340)
                        .frame(maxHeight: .infinity)
                        .panelSurface()
                } else if model.showInspector {
                    InspectorPane(model: model, document: document)
                        .frame(width: 340)
                        .frame(maxHeight: .infinity)
                        .panelSurface()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 10)
            Footer(model: model, document: document)
        }
        // Files anywhere else in the window (the inspector, the chat, the margins) become slides, as on the list
        // (COMFORT 22); the list and the slide, inside, keep their own drops (the innermost target takes it), and a
        // file Drömmer can't use shows the not-allowed pointer here too (COMFORT 48).
        .mediaDrop(document, as: .newSlides)
        .background(Theme.background)
        .background(GeometryReader { g in
            Color.clear
                .onAppear { setNarrow(g.size.width) }
                .onChange(of: g.size.width) { setNarrow(g.size.width) }
        })
        .tint(Theme.accent)   // Nattblå as the tint: text buttons and picker values are drawn in it (5.7 : 1); segmented controls, which put white text on it, take the fill themselves
        .onAppear { updateSubtitle() }
        .onChange(of: model.talk) { updateSubtitle() }
        .onReceive(NotificationCenter.default.publisher(for: .toggleInspector)) { note in
            if (note.object as? NSWindow) == document.windowControllers.first?.window { model.showInspector.toggle(); if model.showInspector { model.showChat = false } }
        }
    }

    /// Narrow only when it changes, and after this layout pass: state set while the window lays out re-renders the
    /// slide list while its table is still loading ("reentrant operation in its NSTableView delegate", 3 s after
    /// opening the 250-slide talk).
    func setNarrow(_ width: CGFloat) {
        let narrow = width < 1080
        guard narrow != model.narrow else { return }
        DispatchQueue.main.async { if model.narrow != narrow { model.narrow = narrow } }
    }

    /// "5 slides · 20 min", small beside the talk's name at the top left (Glimmer: the size and zoom beside its name).
    /// Set only when it changes, after this pass (the title bar lays out again when it is set).
    func updateSubtitle() {
        let t = model.talk
        let subtitle = L10n.f("studio.subtitle", L10n.count("count.slides", t.slides.count), t.settings.duration)
        DispatchQueue.main.async {
            if let w = document.windowControllers.first?.window, w.subtitle != subtitle { w.subtitle = subtitle }
        }
    }
}

/// The toolbar's chips, top right (Glimmer's AI, Tools, Layers, Export, ⌘): the panels, the library, Present and ⌘K.
/// In a narrow window they show their icons only; their names stay for VoiceOver.
struct StudioChips: View {
    @Bindable var model: TalkModel
    let document: TalkDocument

    var body: some View {
        HStack(spacing: 6) {
            ChromeChip(title: L10n.t("studio.chipSlides"), systemImage: "sidebar.left", isOn: model.showSlides, showsTitle: !model.narrow) { model.showSlides.toggle() }
            ChromeChip(title: L10n.t("inspector.part.slide"), systemImage: "slider.horizontal.3", isOn: model.showInspector && !model.showChat, showsTitle: !model.narrow) {
                if model.showChat { model.showChat = false; model.showInspector = true } else { model.showInspector.toggle() }
            }
            ChromeChip(title: L10n.t("inspector.part.chat"), systemImage: "sparkles", isOn: model.showChat, showsTitle: !model.narrow) { model.showChat.toggle() }
            ChromeChip(title: L10n.t("studio.chipLibrary"), systemImage: "rectangle.stack", showsTitle: !model.narrow) { LibraryWindow.show() }
            ChromeChip(title: L10n.t("cmd.present.start"), systemImage: "play.fill", showsTitle: !model.narrow) { document.perform("present.start") }
                .disabled(!document.availability("present.start").enabled)
            ChromeChip(title: L10n.t("cmd.app.palette"), systemImage: "command", showsTitle: false) { CommandPalette.show() }
        }
        .padding(.trailing, 6)
    }
}

/// The selected slide's inspector, on its floating panel.
struct InspectorPane: View {
    @Bindable var model: TalkModel
    let document: TalkDocument

    var body: some View {
        if let id = model.selection, let content = model.talk.content(of: id) {
            InspectorView(document: document, id: id, content: content, talk: model.talk)
        } else {
            EmptyState(text: L10n.t("inspector.nothing"))
        }
    }
}

/// The assistant as a right-hand column (Jämmer's shape): its name, where it runs, the conversation, and the field at
/// the bottom.
struct AssistantColumn: View {
    @Bindable var chat: ChatController

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.t("chat.assistant")).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(AIWatch.shared.chatLine)
                    .font(.caption).foregroundStyle(Theme.muted).lineLimit(1).accessibilityIdentifier("chatRunsOn")
                Button { SettingsWindow.show(.services) } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.plain).foregroundStyle(Theme.muted).hoverHighlight()
                    .accessibilityLabel(L10n.t("menu.app.settings"))
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            Theme.edge.frame(height: 1)
            ChatView(chat: chat)
        }
    }
}

/// The omnibar (Glimmer's and Jämmer's): Return runs the command that best matches (⌘K's search over the menus),
/// ⌘Return asks the assistant (the editor chat, under the text notice). An agent never uses it: it is the assistant.
struct Omnibar: View {
    @Bindable var model: TalkModel
    let document: TalkDocument
    @State private var text = ""

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(Theme.accent).accessibilityHidden(true)
            TextField(L10n.t("omnibar.prompt"), text: $text).followsAccessibilityValue($text)
                .textFieldStyle(.plain)
                .accessibilityLabel(L10n.t("omnibar.label"))   // the placeholder goes once something is typed (axaudit WEAK)
                .accessibilityIdentifier("omnibar")
                .onKeyPress(.return, phases: .down) { press in
                    guard press.modifiers.contains(.command) else { return .ignored }
                    ask(); return .handled
                }
                .onSubmit { run() }
            if !model.narrow {   // in a narrow window the hints step aside for the field (they stay in its tooltip)
                Text(L10n.t("omnibar.hints")).font(.caption.monospaced()).foregroundStyle(Theme.muted).lineLimit(1)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .panelSurface(cornerRadius: 10)
        .help(L10n.t("omnibar.hints"))
    }

    func run() {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if CommandPalette.runBest(q) { text = "" } else { NSSound.beep(); model.receipt(L10n.t("palette.none")) }
    }

    func ask() {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        model.showChat = true
        document.chat.draft = q
        document.chat.send()
        text = ""
    }
}

extension Notification.Name {
    static let toggleInspector = Notification.Name("DrommerToggleInspector")
}

/// The selected slide on a 16:9 stage, and its private notes under it. Image and film files can be dropped on it.
struct Canvas: View {
    let content: SlideContent
    let id: UUID
    let talk: Talk
    let document: TalkDocument
    let player: StagePlayer
    @State private var targeted = false

    /// The slide is the hero (the series' shape): 16:9, as large as the free area between the panels allows; the
    /// speaker notes on a raised card under it, scrolling within it when they are long.
    var body: some View {
        VStack(spacing: 12) {
            let stage = preview
            StageView(stage: stage, transition: .dissolve, media: document.stageMedia(for: stage), player: player, compact: true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(targeted ? Theme.accent : Theme.edge, lineWidth: targeted ? 3 : 1))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .mediaDrop(document, as: .onSlide(id), targeted: $targeted)
                .accessibilityLabel(L10n.t("studio.canvas"))
                .onAppear { syncFilm() }
                .onChange(of: content.media) { syncFilm() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .layoutPriority(1)
            if !content.notes.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        SmallCaps(L10n.t("studio.notes"))
                        ForEach(Array(content.notes.enumerated()), id: \.offset) { _, note in Text(note).textSelection(.enabled) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                }
                .frame(maxHeight: 150)
                .fixedSize(horizontal: false, vertical: true)
                .background(Theme.raised, in: .rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.edge, lineWidth: 1))
            }
        }
        .padding(.top, 4)
    }

    /// The slide as the stage would show it, never with private fields (StageSlide).
    var preview: StageState {
        StageState(step: 0, count: 1, epoch: 0, version: 0, blackout: false, insight: "", slide: StageSlide(content),
                   videoPlaying: false, videoWaiting: false, background: talk.appearance.background, transition: talk.appearance.transition)
    }

    /// A film shows its first frame in the Studio; it plays only when presenting.
    func syncFilm() {
        if case .video(let a, _, _) = content.media { player.sync(url: document.mediaURL(for: a), playing: false) } else { player.stop() }
    }
}

// MARK: The slide list

/// One row of the list: a main slide, or a subslide under it.
struct Row: Identifiable, Equatable {
    var id: UUID
    var parent: UUID?
    var number: String
    var content: SlideContent
}

/// Slides with their subslides indented under them; several can be selected; drag to reorder; Cut, Copy and Paste;
/// context menus with the menu bar's slide commands (COMFORT 4, 32, 33, 34).
struct SlideList: View {
    @Bindable var model: TalkModel
    let document: TalkDocument
    /// The selected slide's picture or film in Quick Look, while Space shows it (COMFORT 34).
    @State private var preview: URL?

    /// Which of the list's parts are on: all of them, but in Debug -DrommerTestSlideListMods can name some (move, menu,
    /// drop, overlay, and the List's own: selection, plain, commands; empty: none), for e2e-probe's search for the
    /// NSTableView reentrancy warning at open (2026-11-26: not one of the first four).
    static let modifiers: Set<String> = {
        #if DEBUG
        if let named = UserDefaults.standard.string(forKey: "DrommerTestSlideListMods") {
            return Set(named.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) })
        }
        #endif
        return ["move", "menu", "drop", "overlay", "selection", "plain", "commands"]
    }()
    func has(_ m: String) -> Bool { Self.modifiers.contains(m) }

    var rows: [Row] {
        model.talk.slides.enumerated().flatMap { i, s in
            [Row(id: s.id, parent: nil, number: "\(i + 1)", content: s.content)]
                + s.subslides.enumerated().map { j, sub in Row(id: sub.id, parent: s.id, number: "\(i + 1).\(j + 1)", content: sub.content) }
        }
    }

    var body: some View {
        let rows = self.rows
        let content = ForEach(rows) { row in
            SlideRow(content: row.content, number: row.number, indented: row.parent != nil)
                .tag(row.id)
                .chosenRow(model.selected.contains(row.id))
        }
        .onMove(perform: has("move") ? { from, to in document.moveRows(from, to: to, rows: rows) } : nil)
        ScrollViewReader { proxy in
            Group {
                if has("selection") { List(selection: $model.selected) { content } } else { List { content } }
            }
            // A step selected out of the person's hands (the chat's change) is scrolled into view (COMFORT 56).
            .onChange(of: model.reveal.count) { if let id = model.reveal.id { withAnimation { proxy.scrollTo(id) } } }
        }
        .when(has("plain")) { $0.listStyle(.plain) }
        .scrollContentBackground(.hidden)
        // A row: the slide commands for it (or the selection it is in). The empty part of the list: Paste Here and
        // Add Slide, at the end of the talk (COMFORT 33).
        .when(has("menu")) { $0.contextMenu(forSelectionType: UUID.self) { ids in
            if let one = ids.first {
                CommandItems(document: document, select: ids.count == 1 ? one : (ids.first { model.selected.contains($0) } ?? one), model: model)
            } else {
                Button(L10n.t("studio.pasteHere")) { document.pasteHere() }.disabled(!document.canPasteHere)
                Button(L10n.t("cmd.slide.add")) { model.selected = []; document.perform("slide.add") }
            }
        } }
        .when(has("commands")) { list in
            list.onDeleteCommand { document.perform("slide.delete") }
                .onKeyPress(.space) {
                    guard let id = model.selection, let asset = model.talk.content(of: id)?.media?.assetID,
                          let url = document.mediaURL(for: asset) else { NSSound.beep(); return .handled }
                    preview = url
                    return .handled
                }
                .quickLookPreview($preview)
                .onCopyCommand { document.copySelection() }
                .onCutCommand { document.cutSelection() }
                .onPasteCommand(of: [SlideClip.type, .fileURL]) { providers in document.paste(providers) }
        }
        .when(has("drop")) { $0.mediaDrop(document, as: .newSlides) }
        .when(has("overlay")) { $0.overlay {
            if model.talk.slides.isEmpty {
                Text(L10n.t("studio.listEmpty")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).padding()
            }
        } }
    }
}

extension View {
    /// The modifier when `on`, the view as it is otherwise (fixed for a launch: the view's identity doesn't change).
    @ViewBuilder func when(_ on: Bool, _ modify: (Self) -> some View) -> some View {
        if on { modify(self) } else { self }
    }
}

struct CommandItems: View {
    let document: TalkDocument
    let select: UUID
    let model: TalkModel

    var body: some View {
        ForEach(Operations.commands.filter { $0.menu == "slide" }, id: \.id) { c in
            // Right-clicking a row that isn't selected acts on that row; one in the selection acts on the selection.
            let target: UUID? = model.selected.contains(select) ? nil : select
            let a = document.availability(c.id, for: target)
            Toggle(L10n.t(c.titleKey), isOn: Binding(get: { a.checked }, set: { _ in
                if let target { model.selection = target }
                document.perform(c.id)
            }))
            .disabled(!a.enabled)
            .help(a.reason ?? "")
        }
    }
}

struct SlideRow: View {
    let content: SlideContent
    let number: String
    let indented: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(number).font(.caption.monospacedDigit()).foregroundStyle(Theme.secondary).frame(minWidth: 26, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(content.title.isEmpty ? L10n.t("studio.untitledSlide") : content.title)
                    .foregroundStyle(content.title.isEmpty ? Theme.secondary : .primary)
                    .lineLimit(1)
                if !content.enabled {
                    Text(L10n.t("studio.skipped")).font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            Spacer(minLength: 0)
            if let symbol = MediaSymbol.name(content.media) {
                Image(systemName: symbol).foregroundStyle(Theme.secondary).font(.caption)
                    .accessibilityLabel(MediaSymbol.kindKey(content.media).map(L10n.t) ?? "")
            }
        }
        .padding(.leading, indented ? 18 : 0)
        .opacity(content.enabled ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }
}

enum MediaSymbol {
    static func name(_ media: Media?) -> String? {
        switch media {
        case .image: "photo"
        case .video: "film"
        case .web: "globe"
        case .link: "link"
        case .terminal: "terminal"
        case .poll: "chart.bar"
        case nil: nil
        }
    }

    /// The kind's name in the catalog, for VoiceOver.
    static func kindKey(_ media: Media?) -> String? {
        switch media {
        case .image: "kind.image"
        case .video: "kind.video"
        case .web: "kind.web"
        case .link: "kind.link"
        case .terminal: "kind.terminal"
        case .poll: "kind.poll"
        case nil: nil
        }
    }
}

struct EmptyState: View {
    let text: String
    var body: some View {
        Text(text).font(.title3).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The agent API's address and what happened last (a sibling's request, a refused change, a save to the library).
struct Footer: View {
    let model: TalkModel
    let document: TalkDocument
    @State private var server = AgentServer.shared

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let port = server.port {
                    Label(L10n.f("footer.agents", "127.0.0.1:\(port)"), systemImage: "point.3.connected.trianglepath.dotted")
                } else {
                    Label(L10n.t("footer.agentsOff"), systemImage: "point.3.connected.trianglepath.dotted")
                }
            }
            .fixedSize()
            if let work = model.aiWork {
                ProgressView().controlSize(.mini).accessibilityLabel(L10n.t(work.label))
                Button(L10n.t("ai.stop")) { document.stopAI() }.controlSize(.small).help(L10n.t("ai.stopHelp")).accessibilityIdentifier("jobStop")
            }
            // What agents have running (jobs at /api/v1/jobs), in every talk window, with Stop.
            ForEach(server.agentJobs, id: \.id) { job in
                ProgressView().controlSize(.mini).accessibilityHidden(true)
                Text(L10n.t(job.label)).lineLimit(1)
                Button(L10n.t("ai.stop")) { server.jobs.cancel(job.id) }.controlSize(.small).accessibilityIdentifier("agentJobStop")
                    .accessibilityLabel(L10n.f("ai.stopNamed", L10n.t(job.label)))
            }
            if model.saving {
                // A save writing on another thread that takes a moment (a new talk's media): the window goes on.
                ProgressView().controlSize(.mini).accessibilityHidden(true)
                Text(L10n.t("footer.saving")).lineLimit(1)
            }
            if let status = model.status { Text(status).lineLimit(1).truncationMode(.tail).accessibilityIdentifier("statusLine") }
            // The way to what changed out of sight (COMFORT 56): Show Library, Show (another talk).
            if let action = model.statusAction {
                Button(action.title) { action.run() }.buttonStyle(.link).controlSize(.small).accessibilityIdentifier("statusAction")
            }
            Spacer(minLength: 8)
            Text(L10n.f("footer.slides", model.talk.slides.count, model.talk.slides.reduce(0) { $0 + $1.subslides.count }))
                .lineLimit(1).layoutPriority(-1)
        }
        .font(.caption.monospaced())
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Theme.panel)
        .overlay(alignment: .top) { Theme.edge.frame(height: 1) }
    }
}
