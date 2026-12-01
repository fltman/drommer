import AppKit
import DrommerAI
import DrommerCore
import QuickLook
import SwiftUI

/// The slide library's window (Window › Slide Library, ⇧⌘L): search, look, and add to the talk in front.
@MainActor
enum LibraryWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520), styleMask: [.titled, .closable, .resizable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = L10n.t("library.title")
            w.darkChrome()
            w.titlebarAppearsTransparent = true   // the series' shape: no title band
            w.toolbarStyle = .unifiedCompact
            w.isReleasedWhenClosed = false
            w.host(LibraryView(), .dark)
            w.restoreFrame("LibraryWindow", minimum: NSSize(width: 600, height: 380), otherwise: NSSize(width: 720, height: 520))
            if w.frame.origin == .zero { w.center() }
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
        // .searchable gives its field only a placeholder, which goes once something is typed (axaudit WEAK): the
        // toolbar's search field gets the same words as its name.
        DispatchQueue.main.async {
            for case let item as NSSearchToolbarItem in window?.toolbar?.items ?? [] {
                item.searchField.setAccessibilityLabel(L10n.t("library.search"))
            }
        }
    }
}

struct LibraryView: View {
    @State private var library = LibraryController.shared
    @State private var query = ""
    @State private var selection: UUID?
    @State private var preview: URL?
    @State private var deleteFailure: String?
    @FocusState private var searchFocused: Bool

    var body: some View {
        let found = library.library.search(query)
        VStack(spacing: 0) {
            // An error with a way on (COMFORT 49, 50): the library's folder, where the file that couldn't be read is.
            if let failure = library.failure {
                HStack {
                    StatusLine(.error, failure)
                    Spacer()
                    Button(L10n.t("library.showFolder")) { NSWorkspace.shared.activateFileViewerSelecting([library.store.folder]) }
                }
                .padding()
            }
            if let deleteFailure { StatusLine(.error, deleteFailure).padding(.horizontal).padding(.top, 8) }
            HSplitView {
                List(found, selection: $selection) { e in
                    HStack(spacing: 10) {
                        Thumbnail(url: library.imageURL(for: e))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title.isEmpty ? L10n.t("studio.untitledSlide") : e.title).lineLimit(1)
                            Text(L10n.count("library.row", e.subslideCount)).font(.caption).foregroundStyle(Theme.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .tag(e.id)
                    .chosenRow(selection == e.id)
                }
                // A click chooses a slide, a double-click (or Return) adds it to the talk in front (COMFORT 38).
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let id = ids.first, let e = library.library.slide(id) {
                        Button(L10n.t("library.add")) { add(id) }.disabled(frontTalk == nil)
                        Button(L10n.t("library.delete")) { confirmDelete(e) }
                    }
                } primaryAction: { ids in
                    if let id = ids.first, frontTalk != nil { add(id) }
                }
                // Delete asks first, as the context menu does (COMFORT 26); Space shows the slide's picture in
                // Quick Look (COMFORT 34).
                .onDeleteCommand { if let id = selection, let e = library.library.slide(id) { confirmDelete(e) } }
                .onKeyPress(.space) {
                    guard let id = selection, let e = library.library.slide(id), let url = library.imageURL(for: e) else { NSSound.beep(); return .handled }
                    preview = url
                    return .handled
                }
                .quickLookPreview($preview)
                .frame(minWidth: 260)
                .scrollContentBackground(.hidden)
                .background(Theme.panel)   // the list on the panel, the chosen slide on the background
                .overlay {
                    if found.isEmpty {
                        Text(L10n.t(library.library.slides.isEmpty ? "library.empty" : "library.noMatch")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).padding()
                    }
                }
                Group {
                    if let id = selection, let e = library.library.slide(id) {
                        LibraryDetail(entry: e, imageURL: library.imageURL(for: e))
                    } else {
                        Text(L10n.t("library.choose")).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(minWidth: 300)
            }
            SuggestionsBar(frontTalk: frontTalk)
            HStack {
                if frontTalk == nil { Text(L10n.t("library.noTalk")).font(.caption).foregroundStyle(Theme.secondary) }
                Spacer()
                Button(L10n.t("library.add")) { if let s = selection { add(s) } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil || frontTalk == nil)
                    .help(frontTalk == nil ? L10n.t("library.noTalk") : L10n.t("library.addHelp"))
            }
            .padding(12)
        }
        .background(Theme.background)
        .tint(Theme.accent)   // Nattblå as the tint: text buttons and picker values are drawn in it (5.7 : 1); segmented controls, which put white text on it, take the fill themselves
        .searchable(text: $query, placement: .toolbar, prompt: Text(L10n.t("library.search")))
        // Opened to find a slide: the cursor starts in the search field (COMFORT 62).
        .searchFocused($searchFocused)
        .onAppear { searchFocused = true }
    }

    var frontTalk: TalkDocument? { AppAgentHost.shared.talks.first }

    func add(_ id: UUID) {
        guard let doc = frontTalk else { NSSound.beep(); return }
        let talk = doc.model.talk
        let anchor: UUID? = doc.model.selection.flatMap(talk.locate).map { l in switch l { case .slide(let i), .subslide(let i, _): talk.slides[i].id } }
        do {
            try LibraryController.shared.place(id, in: doc, placement: anchor.map { .after($0) } ?? .end, separate: false)
            doc.showWindows()
        } catch {
            doc.model.status = L10n.f("status.refused", error.message)
        }
    }

    /// Deleting asks first; Cancel is the default, so Return never deletes (COMFORT 60).
    func confirmDelete(_ e: LibrarySlide) {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = L10n.f("library.deleteTitle", e.title.isEmpty ? L10n.t("studio.untitledSlide") : e.title)
        a.informativeText = L10n.t("library.deleteText")
        a.addCancelButton()
        a.addRiskyButton(L10n.t("library.deleteButton"), destructive: true)
        if a.runModal() == .alertSecondButtonReturn {
            deleteFailure = LibraryController.shared.remove(e.id).map { L10n.f("library.deleteFailed", $0) }
            if deleteFailure == nil, selection == e.id { selection = nil }
        }
    }
}

struct Thumbnail: View {
    let url: URL?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.8))
            if let url, let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "rectangle.on.rectangle").foregroundStyle(Theme.secondary)
            }
        }
        .frame(width: 64, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .accessibilityHidden(true)
    }
}

struct LibraryDetail: View {
    let entry: LibrarySlide
    let imageURL: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let url = imageURL, let image = NSImage(contentsOf: url) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel(entry.slide.content.mediaDescription.isEmpty ? L10n.t("kind.image") : entry.slide.content.mediaDescription)
                }
                Text(entry.title.isEmpty ? L10n.t("studio.untitledSlide") : entry.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if !entry.slide.content.accent.isEmpty { Text(entry.slide.content.accent).font(.title3).foregroundStyle(Theme.accent) }
                ForEach(Array(entry.slide.subslides.enumerated()), id: \.offset) { i, s in
                    Text(L10n.f("library.subslideRow", i + 1, s.content.title.isEmpty ? L10n.t("studio.untitledSlide") : s.content.title)).foregroundStyle(Theme.secondary)
                }
                if !entry.slide.content.notes.isEmpty {
                    Text(L10n.t("studio.notes")).font(.headline)
                    ForEach(Array(entry.slide.content.notes.enumerated()), id: \.offset) { _, n in Text(n) }
                }
                Text(L10n.f("library.saved", entry.savedAt.formatted(date: .abbreviated, time: .shortened))).font(.caption).foregroundStyle(Theme.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}


/// "For your audience" (presenter-2 `MaterialSuggestions`): library slides and the speaker's own posts that would add
/// to the talk in front, each with why, an angle, and Add (at the suggested place). A text request.
struct SuggestionsBar: View {
    let frontTalk: TalkDocument?
    @State private var suggestions: [MaterialSuggestions.Suggestion] = []
    @State private var working = false
    @State private var error: String?
    @State private var needsKey = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(L10n.t("suggest.button")) { suggest() }.disabled(frontTalk == nil || working)
                    .help(L10n.t("suggest.help"))
                if working { ProgressView().controlSize(.small) }
                if let error { StatusLine(.error, error).font(.caption).lineLimit(2) }
                // A missing key's way on (COMFORT 50); any other error's is the Suggest button beside it.
                if needsKey { Button(L10n.t("ai.openSettings")) { SettingsWindow.show(.services) }.controlSize(.small) }
            }
            ForEach(suggestions) { s in
                HStack(alignment: .top) {
                    Image(systemName: s.source == .library ? "rectangle.on.rectangle" : "text.bubble").foregroundStyle(Theme.secondary)
                        .accessibilityLabel(L10n.t(s.source == .library ? "suggest.fromLibrary" : "suggest.fromPost"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).bold()
                        Text(s.reason).font(.caption)
                        if !s.angle.isEmpty { Text(s.angle).font(.caption).foregroundStyle(Theme.secondary) }
                    }
                    Spacer()
                    Button(L10n.t("suggest.add")) { add(s) }.accessibilityLabel(L10n.f("suggest.addNamed", s.title))
                }
            }
        }
        .padding(.horizontal, 12)
        // A key saved in Settings since this said one was needed: the line goes (AIWatch).
        .onChange(of: AIWatch.shared.revision) {
            if needsKey, AIWatch.shared.ready(AIChoice.textProvider) { needsKey = false; error = nil }
        }
    }

    func suggest() {
        guard let doc = frontTalk, let model = AIChoice.textModel() else { error = AIChoice.noKeyMessage; needsKey = true; return }
        guard ChatNotice.accept() else { return }
        working = true; error = nil; needsKey = false
        let talk = doc.model.talk, library = LibraryController.shared.library
        let posts = (try? ArchiveAccess.archive?.search(talk.settings.audience + " " + talk.settings.title)) ?? []
        Task {
            do throws(AIError) {
                suggestions = try await MaterialSuggestions.suggest(talk: talk, library: library, posts: posts, model: model)
                if suggestions.isEmpty { error = L10n.t("suggest.none") }
            } catch {
                self.error = error.message
            }
            working = false
        }
    }

    func add(_ s: MaterialSuggestions.Suggestion) {
        guard let doc = frontTalk else { return }
        switch s.source {
        case .library:
            guard let id = UUID(uuidString: s.id) else { return }
            try? LibraryController.shared.place(id, in: doc, placement: s.after.map { .after($0) } ?? .end, separate: false)
        case .linkedin:
            guard let archive = ArchiveAccess.archive else { error = L10n.t("archive.notThere"); return }
            doc.addSlide(fromPost: s.id, archive: archive, after: s.after)
        }
        suggestions.removeAll { $0.id == s.id }
    }
}
