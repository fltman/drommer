import AppKit
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI
import UniformTypeIdentifiers

/// View › Slide Overview (presenter-2's slide sorter, 2026-12-02): the talk's main slides large, in a grid, to see the
/// whole story and put it in order. A slide moves earlier or later with its arrows or by dragging it onto another,
/// its subslides with it; each move is one undo step, as in the list. Clicking a slide opens it in the Studio.
struct SlideOverview: View {
    let document: TalkDocument
    @Bindable var model: TalkModel
    let close: () -> Void
    @AppStorage("DrommerOverviewSize") private var size = 230.0
    @State private var player = StagePlayer()

    var body: some View {
        let talk = model.talk
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L10n.t("overview.title")).font(.title2.bold())
                Text(L10n.f("overview.counts", talk.slides.count, StepRef.steps(of: talk).count)).foregroundStyle(Theme.secondary)
                Spacer()
                Slider(value: $size, in: 150...380, step: 10) { Text(L10n.t("overview.size")) }
                    .frame(width: 200)
                    .accessibilityValue(Text(L10n.f("overview.sizeValue", Int(size))))
                    .accessibilityIdentifier("overviewSize")
            }
            Text(L10n.t("overview.hint")).font(.callout).foregroundStyle(Theme.secondary)
            if talk.slides.isEmpty {
                Text(L10n.t("overview.empty")).foregroundStyle(Theme.secondary).frame(maxWidth: .infinity, minHeight: 200)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size, maximum: size * 1.4), spacing: 16)], spacing: 16) {
                        ForEach(Array(talk.slides.enumerated()), id: \.element.id) { i, slide in
                            card(slide, index: i, count: talk.slides.count, talk: talk)
                        }
                    }
                    .padding(4)
                }
                // The thumbnails stand still: many moving backgrounds at once would only cost.
                .environment(\.stageCalm, true)
            }
            HStack {
                Spacer()
                Button(L10n.t("common.done"), action: close).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 760, idealWidth: 960, minHeight: 520, idealHeight: 680)
    }

    func card(_ slide: Slide, index i: Int, count: Int, talk: Talk) -> some View {
        let c = slide.content
        let title = c.title.isEmpty ? L10n.t("studio.untitledSlide") : c.title
        let stage = StageState(step: 0, count: 1, epoch: 0, version: 0, blackout: false, insight: "", slide: StageSlide(c, talk: talk),
                               videoPlaying: false, videoWaiting: false, background: talk.appearance.background, transition: .dissolve)
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                model.selection = slide.id
                close()
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    StageView(stage: stage, transition: .dissolve, media: document.stageMedia(for: stage), player: player, compact: true)
                        .environment(\.stageWords, .app)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(alignment: .topLeading) {
                            Text(verbatim: String(format: "%02d", i + 1)).font(.caption.monospacedDigit().bold())
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.black.opacity(0.65), in: .rect(cornerRadius: 4)).foregroundStyle(.white).padding(6)
                        }
                        .overlay(alignment: .topTrailing) {
                            if !slide.subslides.isEmpty {
                                Label { Text(verbatim: "\(slide.subslides.count)") } icon: { Image(systemName: "square.stack") }
                                    .font(.caption.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(.black.opacity(0.65), in: .rect(cornerRadius: 4)).foregroundStyle(.white).padding(6)
                            }
                        }
                        .overlay {
                            // A film can't show a frame here (one player for the whole grid): its sign instead.
                            if case .video? = c.media {
                                Image(systemName: "film").font(.system(size: size / 7)).foregroundStyle(.white.opacity(0.75)).accessibilityHidden(true)
                            }
                        }
                        .opacity(c.enabled ? 1 : 0.45)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(model.selection == slide.id ? Theme.accent : .clear, lineWidth: 3))
                    Text(title).font(.callout.weight(.semibold)).lineLimit(1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L10n.t("overview.openHelp"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.f("overview.slide", i + 1, title))
            .accessibilityValue(slide.subslides.isEmpty ? Text(verbatim: "") : Text(L10n.f("overview.subslides", slide.subslides.count)))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("overviewSlide\(i + 1)")
            HStack(spacing: 6) {
                Button { move(slide.id, to: .before(talk.slides[i - 1].id)) } label: { Image(systemName: "arrow.left") }
                    .disabled(i == 0)
                    .help(L10n.t("overview.earlier"))
                    .accessibilityLabel(L10n.f("overview.moveEarlier", title))
                    .accessibilityIdentifier("overviewEarlier\(i + 1)")
                Button { move(slide.id, to: .after(talk.slides[i + 1].id)) } label: { Image(systemName: "arrow.right") }
                    .disabled(i == count - 1)
                    .help(L10n.t("overview.later"))
                    .accessibilityLabel(L10n.f("overview.moveLater", title))
                    .accessibilityIdentifier("overviewLater\(i + 1)")
                if !c.enabled { Text(L10n.t("overview.skipped")).font(.caption).foregroundStyle(Theme.secondary) }
            }
            .buttonStyle(.borderless)
        }
        .draggable(slide.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first.flatMap(UUID.init(uuidString:)), moved != slide.id,
                  let from = talk.slides.firstIndex(where: { $0.id == moved }) else { return false }
            // Dropped on a slide: it takes that slide's place, coming from before it or after it.
            move(moved, to: from < i ? .after(slide.id) : .before(slide.id))
            return true
        }
    }

    func move(_ id: UUID, to placement: Placement) {
        do throws(EditError) {
            try document.apply([.moveSlide(id: id, parent: nil, placement: placement)], actionName: L10n.t("op.slide_move"), separate: false)
        } catch {
            NSSound.beep()
            model.status = L10n.f("status.refused", error.message)
        }
    }
}
