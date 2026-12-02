import AppKit
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI
import UniformTypeIdentifiers

/// Changing one slide from the window: each change one named undo step through `TalkEdit` (COMFORT 30, 39).
@MainActor
extension TalkDocument {
    func update(_ id: UUID, _ undoKey: String, _ change: (inout SlidePatch) -> Void) {
        var p = SlidePatch()
        change(&p)
        do { try apply([.updateSlide(id: id, patch: p)], actionName: L10n.t(undoKey), separate: false) } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }

    func updateTranslation(_ id: UUID, language: String, _ change: (inout SlideTranslation) -> Void) {
        var t = model.talk.content(of: id)?.translations[language] ?? SlideTranslation()
        change(&t)
        let empty = t == SlideTranslation()
        do { try apply([.setTranslation(id: id, language: language, translation: empty ? nil : t)], actionName: L10n.t("op.translation_set"), separate: false) } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }

    /// Adds image or film bytes and puts them on a slide, as one step. `film` true: as its background film.
    func setMedia(_ data: Data, name: String, on id: UUID, asBackground: Bool = false) {
        do throws(EditError) {
            let asset = try TalkPackage.asset(for: data, name: name)
            if asBackground, asset.kind != .video { throw EditError("wrong_asset_kind", L10n.t("inspector.needFilm")) }
            storeMedia(data, file: asset.file)
            var p = SlidePatch()
            if asBackground { p.backgroundFilm = .some(asset.id) } else {
                p.media = .some(asset.kind == .image ? .image(asset: asset.id) : .video(asset: asset.id, autoplay: true, startLabel: ""))
            }
            let add: [TalkEdit] = model.talk.asset(asset.id) == nil ? [.addAsset(asset)] : []
            try apply(add + [.updateSlide(id: id, patch: p)], actionName: L10n.t(asset.kind == .image ? "undo.chooseImage" : "undo.chooseFilm"), separate: false)
        } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }

    /// Choose File… for a slide's image or film (or its background film).
    func chooseMedia(for id: UUID, films: Bool, asBackground: Bool = false) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = films ? [.movie, .mpeg4Movie, .quickTimeMovie] : [.image]
        panel.allowsMultipleSelection = false
        guard let window = windowControllers.first?.window else { return }
        panel.beginSheetModal(for: window) { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url, let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return }
                self.setMedia(data, name: url.lastPathComponent, on: id, asBackground: asBackground)
            }
        }
    }
}

/// The selected slide's inspector (PLAN §2.10): Slide, Media & QR, Notes and Language, each field one step.
struct InspectorView: View {
    let document: TalkDocument
    let id: UUID
    let content: SlideContent
    let talk: Talk
    @State private var tab = Tab.slide
    @State private var language = ""

    enum Tab: String, CaseIterable { case slide, media, notes, language }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L10n.t("inspector.tabs"), selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text(L10n.t("inspector.tab.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.segmented)
            .tint(Theme.accentFill)   // white on the chosen segment: 4.8 : 1 on the fill, 3.2 on Nattblå
            .labelsHidden()
            .padding(10)
            Form {
                switch tab {
                case .slide: slideSection
                case .media: mediaSection
                case .notes: notesSection
                case .language: languageSection
                }
            }
            .formStyle(.grouped)
            .environment(\.stackedFields, true)   // labels above the text: the inspector is too narrow beside them
            .scrollContentBackground(.hidden)   // on the panel, not grey grouped rows
            // Picker values here are drawn as text: Nattblå (5.0 : 1 on these rows), not the fill (3.3).
            .tint(Theme.accent)
        }
        .id(id)
    }

    // MARK: Slide

    /// The step before this slide in presenting order, for trying its entrance; nil when it comes first or is skipped.
    var entrancePair: TransitionTryout.Pair? {
        let steps = StepRef.steps(of: talk)
        guard let i = steps.firstIndex(where: { ($0.subslide ?? $0.slide) == id }), i > 0,
              let from = talk.content(of: steps[i - 1].subslide ?? steps[i - 1].slide) else { return nil }
        return .init(from: from, to: content, sameSlide: steps[i - 1].slide == steps[i].slide,
                     chapter: talk.slides.firstIndex { $0.id == steps[i].slide } ?? 0)
    }

    @ViewBuilder var slideSection: some View {
        Section {
            CommitField(label: L10n.t("inspector.title"), value: content.title, axID: "inspectorTitle") { v in document.update(id, "undo.title") { $0.title = v } }
            CommitField(label: L10n.t("inspector.accent"), value: content.accent) { v in document.update(id, "undo.accent") { $0.accent = v } }
            Toggle(L10n.t("inspector.showTitle"), isOn: Binding(get: { content.showTitle }, set: { v in document.update(id, "undo.showTitle") { $0.showTitle = v } }))
            Toggle(L10n.t("inspector.skip"), isOn: Binding(get: { !content.enabled }, set: { v in document.update(id, v ? "undo.skip" : "undo.include") { $0.enabled = !v } }))
        }
        Section(header: SmallCaps(L10n.t("inspector.transition"))) {
            Picker(L10n.t("inspector.entrance"), selection: Binding(get: { content.transition?.rawValue ?? "" }, set: { v in
                document.update(id, "undo.transition") { $0.transition = .some(TransitionStyle(rawValue: v)) }
            })) {
                Text(L10n.t("inspector.followTalk")).tag("")
                ForEach(TransitionStyle.allCases, id: \.self) { Text(L10n.t("transition.\($0.rawValue)")).tag($0.rawValue) }
            }
            // This slide's entrance from the step before it, as presenting plays it (2026-12-02).
            if let pair = entrancePair {
                TransitionTryout(document: document, talk: talk, slidePair: pair, stacked: true, axID: "tryTransitionSlide")
            } else {
                Text(L10n.t("inspector.tryNoStepBefore")).font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        Section(header: SmallCaps(L10n.t("inspector.qr"))) {
            CommitURL(label: L10n.t("inspector.qrURL"), value: content.qr?.url ?? "") { v in
                document.update(id, "undo.qr") { $0.qr = .some(v.isEmpty ? nil : QRCode(url: v, position: content.qr?.position ?? .bottomRight)) }
            }
            if let qr = content.qr {
                Picker(L10n.t("inspector.qrCorner"), selection: Binding(get: { qr.position }, set: { v in
                    document.update(id, "undo.qr") { $0.qr = .some(QRCode(url: qr.url, position: v)) }
                })) {
                    ForEach(QRPosition.allCases, id: \.self) { Text(L10n.t("corner.\($0.rawValue)")).tag($0) }
                }
            }
        }
    }

    // MARK: Media

    enum Kind: String, CaseIterable { case none, image, video, web, link, terminal, poll }

    var kind: Kind {
        switch content.media {
        case nil: .none
        case .image: .image
        case .video: .video
        case .web: .web
        case .link: .link
        case .terminal: .terminal
        case .poll: .poll
        }
    }

    @ViewBuilder var mediaSection: some View {
        Section {
            Picker(L10n.t("inspector.kind"), selection: Binding(get: { kind }, set: { setKind($0) })) {
                ForEach(Kind.allCases, id: \.self) { Text(L10n.t("kind.\($0.rawValue)")).tag($0) }
            }
            // Pictures made with Generate Image are kept in the talk (COMFORT 59); here the person sees and tidies them.
            if talk.assets.contains(where: { $0.paid == true }) {
                Button(L10n.t("generated.button")) { document.showGenerated(for: id) }
            }
            switch content.media {
            case .image(let a):
                LabeledContent(L10n.t("inspector.file")) { Text(verbatim: talk.asset(a)?.name ?? a).foregroundStyle(Theme.secondary) }
                // One row when the three fit at their full width, else two, else one each: never a cut-off title
                // (Anders 2026-11-28: "Choose Im…", "Generate I…", "Describe w…" in the 340-point inspector).
                let choose = Button(L10n.t("inspector.chooseImage")) { document.chooseMedia(for: id, films: false) }.fixedSize()
                let make = Button(L10n.t("ai.generateImage")) { generate(hasImage: true) }.help(L10n.t("ai.generateHelp")).fixedSize()
                let describe = Button(L10n.t("ai.describe")) { document.describeImage(for: id) }.help(L10n.t("ai.describeHelp")).fixedSize()
                ViewThatFits(in: .horizontal) {
                    HStack { choose; make; describe }
                    VStack(alignment: .leading, spacing: 8) { HStack { choose; make }; describe }
                    VStack(alignment: .leading, spacing: 8) { choose; make; describe }
                }
                Button(L10n.t("cmd.media.editInGlimmer")) { LinkedEdits.shared.edit(document, slide: id, in: "glimmer") }
                Toggle(L10n.t("inspector.fullscreen"), isOn: bool(\.fullscreenMedia, "undo.fullscreen") { p, v in p.fullscreenMedia = v })
            case .video(let a, let autoplay, let startLabel):
                LabeledContent(L10n.t("inspector.file")) { Text(verbatim: talk.asset(a)?.name ?? a).foregroundStyle(Theme.secondary) }
                Button(L10n.t("inspector.chooseFilm")) { document.chooseMedia(for: id, films: true) }
                Toggle(L10n.t("inspector.autoplay"), isOn: Binding(get: { autoplay }, set: { v in
                    document.update(id, "undo.autoplay") { $0.media = .some(.video(asset: a, autoplay: v, startLabel: startLabel)) }
                }))
                Toggle(L10n.t("inspector.fullscreen"), isOn: bool(\.fullscreenMedia, "undo.fullscreen") { p, v in p.fullscreenMedia = v })
                Toggle(L10n.t("inspector.backdrop"), isOn: bool(\.videoBackdrop, "undo.backdrop") { p, v in p.videoBackdrop = v })
                Toggle(L10n.t("inspector.nextWhenFilmEnds"), isOn: bool(\.nextWhenFilmEnds, "undo.nextWhenFilmEnds") { p, v in p.nextWhenFilmEnds = v })
                    .help(L10n.t("inspector.nextWhenFilmEndsHelp"))
                FilmFlashNote(document: document, asset: a)
                CaptionControls(document: document, slide: id, asset: a, track: content.captionTrack)
                Button(L10n.t("cmd.media.editInFlimmer")) { LinkedEdits.shared.edit(document, slide: id, in: "flimmer") }
            case .web(let u):
                CommitURL(label: L10n.t("inspector.url"), value: u) { v in if !v.isEmpty { document.update(id, "undo.url") { $0.media = .some(.web(url: v)) } } }
            case .link(let u):
                CommitURL(label: L10n.t("inspector.url"), value: u) { v in if !v.isEmpty { document.update(id, "undo.url") { $0.media = .some(.link(url: v)) } } }
            case .terminal(let prompt, let thinking, let auto):
                CommitField(label: L10n.t("inspector.prompt"), value: prompt, axis: .vertical) { v in
                    document.update(id, "undo.prompt") { $0.media = .some(.terminal(prompt: v, showThinking: thinking, autoAdvance: auto)) }
                }
                Toggle(L10n.t("inspector.thinking"), isOn: Binding(get: { thinking }, set: { v in
                    document.update(id, "undo.prompt") { $0.media = .some(.terminal(prompt: prompt, showThinking: v, autoAdvance: auto)) }
                }))
                Toggle(L10n.t("inspector.autoAdvance"), isOn: Binding(get: { auto }, set: { v in
                    document.update(id, "undo.prompt") { $0.media = .some(.terminal(prompt: prompt, showThinking: thinking, autoAdvance: v)) }
                }))
            case .poll(let q, let options):
                CommitField(label: L10n.t("inspector.question"), value: q) { v in setPoll(v, options) }
                CommitLines(label: L10n.t("inspector.options"), value: options) { v in setPoll(q, v) }
                Text(L10n.t("inspector.pollRules")).font(.caption).foregroundStyle(Theme.secondary)
            case nil:
                Text(L10n.t("inspector.noMedia")).foregroundStyle(Theme.secondary)
                Button(L10n.t("ai.generateImage")) { generate(hasImage: false) }.help(L10n.t("ai.generateHelp"))
            }
        }
        Section(header: SmallCaps(L10n.t("inspector.backgroundFilm"))) {
            LabeledContent(L10n.t("inspector.file")) { Text(verbatim: content.backgroundFilm.flatMap { talk.asset($0)?.name } ?? L10n.t("inspector.none")).foregroundStyle(Theme.secondary) }
            if let film = content.backgroundFilm { FilmFlashNote(document: document, asset: film) }
            HStack {
                Button(L10n.t("inspector.chooseFilm")) { document.chooseMedia(for: id, films: true, asBackground: true) }
                if content.backgroundFilm != nil {
                    Button(L10n.t("inspector.remove")) { document.update(id, "undo.backgroundFilm") { $0.backgroundFilm = .some(nil) } }
                }
            }
        }
    }

    func generate(hasImage: Bool) {
        document.showSheet { close in GenerateImageView(document: document, id: id, hasImage: hasImage, close: close) }
    }

    func bool(_ key: KeyPath<SlideContent, Bool>, _ undo: String, _ set: @escaping (inout SlidePatch, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { content[keyPath: key] }, set: { v in document.update(id, undo) { set(&$0, v) } })
    }

    func setPoll(_ q: String, _ options: [String]) {
        let clean = options.map { String($0.prefix(Media.pollOptionLimit)) }
        guard !q.isEmpty, Media.pollOptions.contains(clean.count), Set(clean.map { $0.lowercased() }).count == clean.count else {
            NSSound.beep(); document.model.status = L10n.t("inspector.pollRules"); return
        }
        document.update(id, "undo.poll") { $0.media = .some(.poll(question: String(q.prefix(Media.pollQuestionLimit)), options: clean)) }
    }

    /// Another kind: image and film ask for a file first (nothing changes if the person cancels).
    func setKind(_ k: Kind) {
        guard k != kind else { return }
        switch k {
        case .none: document.update(id, "undo.media") { $0.media = .some(nil) }
        case .image: document.chooseMedia(for: id, films: false)
        case .video: document.chooseMedia(for: id, films: true)
        case .web: document.update(id, "undo.media") { $0.media = .some(.web(url: "https://example.com")) }
        case .link: document.update(id, "undo.media") { $0.media = .some(.link(url: "https://example.com")) }
        case .terminal: document.update(id, "undo.media") { $0.media = .some(.terminal(prompt: content.title, showThinking: true, autoAdvance: true)) }
        case .poll: document.update(id, "undo.media") { $0.media = .some(.poll(question: content.title.isEmpty ? L10n.t("inspector.newQuestion") : content.title, options: [L10n.t("inspector.optionA"), L10n.t("inspector.optionB")])) }
        }
    }

    // MARK: Notes (private)

    @ViewBuilder var notesSection: some View {
        Section {
            Text(L10n.t("inspector.private")).font(.caption).foregroundStyle(Theme.secondary)
            CommitLines(label: L10n.t("inspector.notes"), value: content.notes) { v in document.update(id, "undo.notes") { $0.notes = v } }
            CommitField(label: L10n.t("inspector.question"), value: content.question) { v in document.update(id, "undo.question") { $0.question = v } }
            CommitField(label: L10n.t("inspector.cue"), value: content.cue) { v in document.update(id, "undo.cue") { $0.cue = v } }
            CommitField(label: L10n.t("inspector.summary"), value: content.summary, axis: .vertical) { v in document.update(id, "undo.summary") { $0.summary = v } }
            CommitLines(label: L10n.t("inspector.points"), value: content.points) { v in document.update(id, "undo.points") { $0.points = v } }
            CommitField(label: L10n.t("inspector.keywords"), value: content.keywords.joined(separator: ", ")) { v in
                document.update(id, "undo.keywords") { $0.keywords = v.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
            }
        }
        Section(header: SmallCaps(L10n.t("inspector.source"))) {
            CommitField(label: L10n.t("inspector.sourceText"), value: content.sourceText, axis: .vertical) { v in document.update(id, "undo.source") { $0.sourceText = v } }
            CommitURL(label: L10n.t("inspector.sourceURL"), value: content.sourceURL) { v in document.update(id, "undo.source") { $0.sourceURL = v } }
            CommitField(label: L10n.t("inspector.mediaDescription"), value: content.mediaDescription, axis: .vertical) { v in document.update(id, "undo.mediaDescription") { $0.mediaDescription = v } }
        }
    }

    // MARK: Language

    @ViewBuilder var languageSection: some View {
        let others = TalkSettings.languages.filter { $0 != talk.settings.language }
        let lang = others.contains(language) ? language : (others.first ?? "en")
        let t = content.translations[lang] ?? SlideTranslation()
        Section {
            Picker(L10n.t("inspector.version"), selection: Binding(get: { lang }, set: { language = $0 })) {
                ForEach(others, id: \.self) { Text(L10n.t("language.\($0)")).tag($0) }
            }
            Text(L10n.f("inspector.versionHelp", L10n.t("language.\(talk.settings.language)"))).font(.caption).foregroundStyle(Theme.secondary)
            Button(L10n.t("ai.translate")) { document.translate(id, to: lang) }.help(L10n.t("ai.translateHelp"))
            CommitField(label: L10n.t("inspector.title"), value: t.title ?? "", prompt: content.title) { v in
                document.updateTranslation(id, language: lang) { $0.title = v.isEmpty ? nil : v }
            }
            CommitField(label: L10n.t("inspector.accent"), value: t.accent ?? "", prompt: content.accent) { v in
                document.updateTranslation(id, language: lang) { $0.accent = v.isEmpty ? nil : v }
            }
            CommitLines(label: L10n.t("inspector.notes"), value: t.notes ?? []) { v in
                document.updateTranslation(id, language: lang) { $0.notes = v.isEmpty ? nil : v }
            }
            CommitField(label: L10n.t("inspector.question"), value: t.question ?? "", prompt: content.question) { v in
                document.updateTranslation(id, language: lang) { $0.question = v.isEmpty ? nil : v }
            }
        }
    }
}

/// A film that may flash more than three times a second (F4): said under it, with where. Their own film: nothing is
/// blocked or changed. The check runs once, in the background, when the film is first shown here.
struct FilmFlashNote: View {
    let document: TalkDocument
    let asset: String

    var body: some View {
        Group {
            if let f = document.model.filmFlashes[asset], f.flashes {
                StatusLine(.warning, L10n.f("inspector.filmFlashes", FilmFlashNote.time(f.at ?? 0)))
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task(id: asset) { document.checkFilm(asset) }
    }

    static func time(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
