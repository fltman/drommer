import AppKit
import DrommerAgent
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI
import UniformTypeIdentifiers

/// The Studio (PLAN §2.10): the slide tree on the left, the slide as the audience will see it in the middle (the
/// stage's own view, so what you see is what is shown), and the inspector on the right.
struct StudioView: View {
    @Bindable var model: TalkModel
    let document: TalkDocument
    @State private var showInspector = true
    @State private var player = StagePlayer()

    var body: some View {
        NavigationSplitView {
            SlideList(model: model, document: document)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 380)
        } detail: {
            VStack(spacing: 0) {
                if let id = model.selection, let content = model.talk.content(of: id) {
                    Canvas(content: content, id: id, talk: model.talk, document: document, player: player)
                } else {
                    EmptyState(text: L10n.t(model.talk.slides.isEmpty ? "studio.empty" : (model.selected.count > 1 ? "studio.manySelected" : "studio.noSelection")))
                        .dropDestination(for: URL.self) { urls, _ in document.dropFiles(urls, as: .newSlides); return true }
                }
                Footer(model: model, document: document)
            }
            .inspector(isPresented: $showInspector) {
                InspectorPane(model: model, document: document)
                    .inspectorColumnWidth(min: 280, ideal: 340, max: 520)
            }
        }
        .background(Theme.background)
        .tint(Theme.accent)   // Nattblå as the tint: text buttons and picker values are drawn in it (5.7 : 1); segmented controls, which put white text on it, take the fill themselves
        .navigationTitle(model.talk.settings.title.isEmpty ? document.displayName : model.talk.settings.title)
        .onReceive(NotificationCenter.default.publisher(for: .toggleInspector)) { note in
            if (note.object as? NSWindow) == document.windowControllers.first?.window { showInspector.toggle() }
        }
    }
}

/// The inspector's two parts: the selected slide, and the chat, which works with or without a selection.
struct InspectorPane: View {
    @Bindable var model: TalkModel
    let document: TalkDocument
    @State private var showChat = false

    var body: some View {
        VStack(spacing: 0) {
            // The series' chips (THEME.md): which part the pane shows; the on one is marked selected for VoiceOver.
            HStack(spacing: 8) {
                ChromeChip(title: L10n.t("inspector.part.slide"), systemImage: "slider.horizontal.3", isOn: !showChat) { showChat = false }
                ChromeChip(title: L10n.t("inspector.part.chat"), systemImage: "bubble.left.and.text.bubble.right", isOn: showChat) { showChat = true }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.t("inspector.parts"))
            .padding([.horizontal, .top], 10)
            if showChat {
                ChatView(chat: document.chat)
            } else if let id = model.selection, let content = model.talk.content(of: id) {
                InspectorView(document: document, id: id, content: content, talk: model.talk)
            } else {
                EmptyState(text: L10n.t("inspector.nothing"))
            }
        }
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                StageView(stage: preview, transition: .dissolve, media: document.stageMedia, player: player, compact: true)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(targeted ? Theme.accent : Theme.edge, lineWidth: targeted ? 3 : 1))
                    .shadow(radius: 6, y: 2)
                    .dropDestination(for: URL.self) { urls, _ in document.dropFiles(urls, as: .onSlide(id)); return true } isTargeted: { targeted = $0 }
                    .accessibilityLabel(L10n.t("studio.canvas"))
                    .onAppear { syncFilm() }
                    .onChange(of: content.media) { syncFilm() }
                if !content.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.t("studio.notes")).font(.headline)
                        ForEach(Array(content.notes.enumerated()), id: \.offset) { _, note in Text(note).textSelection(.enabled) }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1200)
            .frame(maxWidth: .infinity)
        }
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

    var rows: [Row] {
        model.talk.slides.enumerated().flatMap { i, s in
            [Row(id: s.id, parent: nil, number: "\(i + 1)", content: s.content)]
                + s.subslides.enumerated().map { j, sub in Row(id: sub.id, parent: s.id, number: "\(i + 1).\(j + 1)", content: sub.content) }
        }
    }

    var body: some View {
        let rows = self.rows
        List(selection: $model.selected) {
            ForEach(rows) { row in
                SlideRow(content: row.content, number: row.number, indented: row.parent != nil)
                    .tag(row.id)
            }
            .onMove { from, to in document.moveRows(from, to: to, rows: rows) }
        }
        .listStyle(.sidebar)
        // A row: the slide commands for it (or the selection it is in). The empty part of the list: Paste Here and
        // Add Slide, at the end of the talk (COMFORT 33).
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let one = ids.first {
                CommandItems(document: document, select: ids.count == 1 ? one : (ids.first { model.selected.contains($0) } ?? one), model: model)
            } else {
                Button(L10n.t("studio.pasteHere")) { document.pasteHere() }.disabled(!document.canPasteHere)
                Button(L10n.t("cmd.slide.add")) { model.selected = []; document.perform("slide.add") }
            }
        }
        .onDeleteCommand { document.perform("slide.delete") }
        .onCopyCommand { document.copySelection() }
        .onCutCommand { document.cutSelection() }
        .onPasteCommand(of: [SlideClip.type, .fileURL]) { providers in document.paste(providers) }
        .dropDestination(for: URL.self) { urls, _ in document.dropFiles(urls, as: .newSlides); return true }
        .overlay {
            if model.talk.slides.isEmpty {
                Text(L10n.t("studio.listEmpty")).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
            }
        }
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
            Text(number).font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(minWidth: 26, alignment: .trailing)
            VStack(alignment: .leading, spacing: 1) {
                Text(content.title.isEmpty ? L10n.t("studio.untitledSlide") : content.title)
                    .foregroundStyle(content.title.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
                if !content.enabled {
                    Text(L10n.t("studio.skipped")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if let symbol = MediaSymbol.name(content.media) {
                Image(systemName: symbol).foregroundStyle(.secondary).font(.caption)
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
        Text(text).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(40)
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
            if let status = model.status { Text(status).lineLimit(1).truncationMode(.tail) }
            Spacer(minLength: 8)
            Text(L10n.f("footer.slides", model.talk.slides.count, model.talk.slides.reduce(0) { $0 + $1.subslides.count }))
                .lineLimit(1).layoutPriority(-1)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.panel)
        .overlay(alignment: .top) { Theme.edge.frame(height: 1) }
    }
}
