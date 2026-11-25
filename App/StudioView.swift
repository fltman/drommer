import DrommerAgent
import DrommerCore
import SwiftUI

/// The Studio, phase 0: the slide tree on the left and the selected slide on the right, as the stage would show
/// it, with its private notes below. Editing in place comes in phase 2; today slides are made from the Slide menu,
/// the list's context menu and the agent API.
struct StudioView: View {
    @Bindable var model: TalkModel
    let document: TalkDocument

    var body: some View {
        NavigationSplitView {
            SlideList(model: model, document: document)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 380)
        } detail: {
            VStack(spacing: 0) {
                if let id = model.selection, let content = model.talk.content(of: id) {
                    SlideDetail(content: content, document: document)
                } else {
                    EmptyState(text: L10n.t(model.talk.slides.isEmpty ? "studio.empty" : "studio.noSelection"))
                }
                Footer(model: model)
            }
        }
        .navigationTitle(model.talk.settings.title.isEmpty ? document.displayName : model.talk.settings.title)
    }
}

/// Slides with their subslides indented under them. Context menus offer the menu bar's slide commands (COMFORT 4).
struct SlideList: View {
    @Bindable var model: TalkModel
    let document: TalkDocument

    var body: some View {
        List(selection: $model.selection) {
            ForEach(Array(model.talk.slides.enumerated()), id: \.element.id) { index, slide in
                SlideRow(content: slide.content, number: "\(index + 1)", indented: false)
                    .tag(slide.id)
                    .contextMenu { CommandItems(document: document, select: slide.id, model: model) }
                ForEach(Array(slide.subslides.enumerated()), id: \.element.id) { j, sub in
                    SlideRow(content: sub.content, number: "\(index + 1).\(j + 1)", indented: true)
                        .tag(sub.id)
                        .contextMenu { CommandItems(document: document, select: sub.id, model: model) }
                }
            }
        }
        .listStyle(.sidebar)
        .onDeleteCommand { document.perform("slide.delete") }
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
            let a = document.availability(c.id, for: select)
            Toggle(L10n.t(c.titleKey), isOn: Binding(get: { a.checked }, set: { _ in
                model.selection = select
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
            if let symbol = MediaSymbol.name(content.media) { Image(systemName: symbol).foregroundStyle(.secondary).font(.caption) }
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
}

/// The slide as the audience would see it (a 16:9 preview), then its private parts.
struct SlideDetail: View {
    let content: SlideContent
    let document: TalkDocument

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StagePreview(content: content, document: document)
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(radius: 6, y: 2)
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.t("studio.notes")).font(.headline)
                    if content.notes.isEmpty {
                        Text(L10n.t("studio.noNotes")).foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(content.notes.enumerated()), id: \.offset) { _, note in
                            Text(note).textSelection(.enabled)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }
}

struct StagePreview: View {
    let content: SlideContent
    let document: TalkDocument

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / 1920
            ZStack {
                Color(red: 0.03, green: 0.035, blue: 0.06)
                media(scale: scale)
                if content.showTitle, !(content.title.isEmpty && content.accent.isEmpty) {
                    VStack(spacing: 8 * scale) {
                        Text(content.title).font(.system(size: 84 * scale, weight: .semibold))
                        if !content.accent.isEmpty { Text(content.accent).font(.system(size: 84 * scale, weight: .semibold)).foregroundStyle(Color.accentColor) }
                    }
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 12 * scale)
                    .padding(80 * scale)
                    .frame(maxHeight: .infinity, alignment: hasPicture ? .top : .center)
                }
                if let qr = content.qr {
                    Image(systemName: "qrcode").font(.system(size: 160 * scale)).foregroundStyle(.white)
                        .padding(60 * scale)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment(qr.position))
                        .accessibilityLabel(qr.url)
                }
            }
        }
    }

    var hasPicture: Bool { if case .image = content.media { true } else { false } }

    @ViewBuilder func media(scale: CGFloat) -> some View {
        switch content.media {
        case .image(let asset):
            if let data = document.imageData(for: asset), let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: content.fullscreenMedia ? .fill : .fit)
                    .padding(content.fullscreenMedia ? 0 : 60 * scale)
            } else {
                Label(L10n.t("studio.media.missing"), systemImage: "exclamationmark.triangle").foregroundStyle(.white.opacity(0.7))
            }
        case .video(let asset, _, _):
            Label(L10n.f("studio.media.video", document.talk.asset(asset)?.name ?? asset), systemImage: "film").foregroundStyle(.white.opacity(0.8))
        case .web(let url):
            Label(L10n.f("studio.media.web", url), systemImage: "globe").foregroundStyle(.white.opacity(0.8))
        case .link(let url):
            Label(L10n.f("studio.media.link", url), systemImage: "link").foregroundStyle(.white.opacity(0.8))
        case .terminal(let prompt, _, _):
            Text(prompt.isEmpty ? L10n.t("studio.media.terminal") : prompt)
                .font(.system(size: 40 * scale, design: .monospaced)).foregroundStyle(Color(red: 0.3, green: 1, blue: 0.5))
                .padding(80 * scale).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .poll(let question, _):
            Label(L10n.f("studio.media.poll", question), systemImage: "chart.bar").foregroundStyle(.white.opacity(0.8))
        case nil:
            EmptyView()
        }
    }

    func alignment(_ p: QRPosition) -> Alignment {
        switch p {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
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

/// The agent API's address and what happened last (a sibling's request, a refused change).
struct Footer: View {
    let model: TalkModel
    @State private var server = AgentServer.shared

    var body: some View {
        HStack(spacing: 12) {
            if let port = server.port {
                Label(L10n.f("footer.agents", "127.0.0.1:\(port)"), systemImage: "point.3.connected.trianglepath.dotted")
            } else {
                Label(L10n.t("footer.agentsOff"), systemImage: "point.3.connected.trianglepath.dotted")
            }
            if let status = model.status { Text(status).lineLimit(1) }
            Spacer()
            Text(L10n.f("footer.slides", model.talk.slides.count, model.talk.slides.reduce(0) { $0 + $1.subslides.count }))
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.bar)
    }
}
