import DrommerCore
import DrommerSession
import SwiftUI

/// The audience's stage (PLAN §2.4): only media, a QR code, the optional title and the big live insight; nothing
/// else fills the scene (presenter-2's decision from trying it). Laid out on a 1920×1080 canvas and scaled to fit.
///
/// The view is keyed by step, so a step change made inside `withAnimation` runs the entrance `transition`:
/// Morph moves the title, media and QR code that both steps have to their new places; Dream Light fades through
/// soft focus. The other effects come in phase 6 and use Dream Light until then.
public struct StageView: View {
    public var stage: StageState
    public var transition: TransitionStyle
    public var media: StageMediaFiles
    public var player: StagePlayer
    /// The presenter's preview: smaller, no live web page.
    public var compact: Bool
    /// The live poll on a poll slide: its join code, and the result once revealed. Public by construction.
    public var poll: StagePoll?
    /// Audience SMS: the number to text, and the card on screen. Public by construction.
    public var sms: StageSMS?

    @Namespace private var morph
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(stage: StageState, transition: TransitionStyle, media: StageMediaFiles, player: StagePlayer, compact: Bool = false,
                poll: StagePoll? = nil, sms: StageSMS? = nil) {
        self.poll = poll
        self.sms = sms
        self.stage = stage
        self.transition = transition
        self.media = media
        self.player = player
        self.compact = compact
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / 1920, geo.size.height / 1080)
            ZStack {
                StageBackground(background: stage.background, paused: stage.blackout)
                if let slide = stage.slide {
                    SlideScene(slide: slide, step: stage.step, media: media, player: player, compact: compact,
                               videoPlaying: stage.videoPlaying, scale: scale, morph: morphing ? morph : nil)
                        .id(stage.step)
                        .transition(entrance)
                }
                if let poll, case .poll(let question, let options)? = stage.slide?.media {
                    PollOverlay(poll: poll, question: question, options: options, scale: scale)
                        .transition(.opacity)
                }
                if !stage.insight.isEmpty {
                    Text(stage.insight)
                        .font(.system(size: (stage.slide?.media == nil ? 110 : 64) * scale, weight: .semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .shadow(color: .black.opacity(0.7), radius: 18 * scale)
                        .padding(.horizontal, 140 * scale)
                        .frame(maxHeight: .infinity, alignment: stage.slide?.media == nil ? .center : .bottom)
                        .padding(.bottom, 90 * scale)
                        .transition(.opacity)
                        .id("insight-\(stage.insight)")
                }
                if let sms { SMSOverlay(sms: sms, scale: scale) }
                Color.black.opacity(stage.blackout ? 1 : 0)
                    .animation(.easeInOut(duration: 0.4), value: stage.blackout)
                    .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .background(Color.black)
        .accessibilityElement(children: .contain)
    }

    var morphing: Bool { transition == .morph && !reduceMotion }

    var entrance: AnyTransition {
        if reduceMotion { return .identity }
        switch transition {
        case .morph: return .opacity
        default: return .dreamLight
        }
    }

    /// How long an entrance takes: big changes 500–900 ms (VISION), Dream Light a long breath.
    public static func duration(_ t: TransitionStyle) -> Double {
        switch t {
        case .morph: 0.75
        case .auto: 0.75
        default: 0.9
        }
    }
}

extension AnyTransition {
    /// Dream Light: soft focus and a long exhalation (presenter-2 `dissolve`).
    static var dreamLight: AnyTransition {
        .modifier(active: SoftFocus(radius: 28, opacity: 0, scale: 1.03), identity: SoftFocus(radius: 0, opacity: 1, scale: 1))
    }
}

struct SoftFocus: ViewModifier {
    var radius: CGFloat
    var opacity: Double
    var scale: CGFloat
    func body(content: Content) -> some View {
        content.blur(radius: radius).opacity(opacity).scaleEffect(scale)
    }
}

/// One step's scene.
struct SlideScene: View {
    let slide: StageSlide
    let step: Int
    let media: StageMediaFiles
    let player: StagePlayer
    let compact: Bool
    let videoPlaying: Bool
    let scale: CGFloat
    let morph: Namespace.ID?

    var hasVisual: Bool {
        switch slide.media {
        case .image, .video, .web, .terminal, .poll: true
        case .link, nil: false
        }
    }

    var body: some View {
        ZStack {
            if let film = slide.backgroundFilm.flatMap(media.url) {
                BackgroundFilm(url: film, playing: true).opacity(0.55)
            }
            VStack(spacing: 30 * scale) {
                if slide.showTitle, !(slide.title.isEmpty && slide.accent.isEmpty), !slide.fullscreenMedia {
                    TitleBlock(title: slide.title, accent: slide.accent, size: (hasVisual ? 72 : 110) * scale)
                        .matched("title", in: morph)
                }
                if hasVisual {
                    visual
                        .padding(slide.fullscreenMedia ? 0 : 0)
                        .matched("media", in: morph)
                }
            }
            .padding(slide.fullscreenMedia ? 0 : 90 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if slide.fullscreenMedia, slide.showTitle, !slide.title.isEmpty {
                TitleBlock(title: slide.title, accent: slide.accent, size: 72 * scale)
                    .padding(90 * scale)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            if let qr = slide.qr, let image = QRImage.make(qr.url) {
                Image(nsImage: image).interpolation(.none).resizable()
                    .frame(width: 230 * scale, height: 230 * scale)
                    .padding(14 * scale)
                    .background(RoundedRectangle(cornerRadius: 14 * scale).fill(.white))
                    .padding(60 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: qr.position.alignment)
                    .matched("qr", in: morph)
                    .accessibilityLabel(Text(qr.url))
            }
        }
    }

    @ViewBuilder var visual: some View {
        let fill: ContentMode = slide.fullscreenMedia ? .fill : .fit
        switch slide.media {
        case .image(let asset):
            if let url = media.url(asset), let image = ImageCache.image(url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: fill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                Image(systemName: "photo").font(.system(size: 120 * scale)).foregroundStyle(.white.opacity(0.3))
            }
        case .video(let asset, _, _):
            ZStack {
                if slide.videoBackdrop, !slide.fullscreenMedia {
                    PlayerLayerView(player: player.player, gravity: .resizeAspectFill)
                        .blur(radius: 60 * scale).opacity(0.6).scaleEffect(1.2)
                }
                if media.url(asset) != nil {
                    PlayerLayerView(player: player.player, gravity: slide.fullscreenMedia ? .resizeAspectFill : .resizeAspect)
                } else {
                    Image(systemName: "film").font(.system(size: 120 * scale)).foregroundStyle(.white.opacity(0.3))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .web(let address):
            if compact || URL(string: address) == nil {
                Label(address, systemImage: "globe").font(.system(size: 40 * scale)).foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WebSlide(url: URL(string: address)!).clipShape(RoundedRectangle(cornerRadius: 12 * scale))
            }
        case .terminal(let prompt, _, _):
            Text(prompt)
                .font(.system(size: 54 * scale, weight: .medium, design: .monospaced))
                .foregroundStyle(Color(red: 0.35, green: 1, blue: 0.55))
                .shadow(color: Color(red: 0.2, green: 1, blue: 0.4).opacity(0.6), radius: 10 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(40 * scale)
                .background(Color.black.opacity(0.85))
        case .poll(let question, let options):
            VStack(alignment: .leading, spacing: 24 * scale) {
                Text(question).font(.system(size: 64 * scale, weight: .semibold))
                ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                    HStack(spacing: 24 * scale) {
                        Text(String(UnicodeScalar(UInt8(65 + i)))).font(.system(size: 44 * scale, weight: .bold)).foregroundStyle(Color.accentColor)
                        Text(o).font(.system(size: 48 * scale))
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .link, nil:
            EmptyView()
        }
    }
}

struct TitleBlock: View {
    let title: String
    let accent: String
    let size: CGFloat

    var body: some View {
        VStack(spacing: size * 0.08) {
            if !title.isEmpty { Text(title) }
            if !accent.isEmpty { Text(accent).foregroundStyle(Color.accentColor) }
        }
        .font(.system(size: size, weight: .semibold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .shadow(color: .black.opacity(0.6), radius: size * 0.15)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    @ViewBuilder func matched(_ id: String, in ns: Namespace.ID?) -> some View {
        if let ns { matchedGeometryEffect(id: id, in: ns) } else { self }
    }
}

extension QRPosition {
    var alignment: Alignment {
        switch self {
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }
}

/// What the stage may show of a live poll: the join link and code, how many have voted, and counts once revealed.
public struct StagePoll: Equatable, Sendable {
    public var joinLink: String?
    public var code: String
    public var open: Bool
    public var total: Int
    public var counts: [Int]?
    public init(joinLink: String?, code: String, open: Bool, total: Int, counts: [Int]?) {
        self.joinLink = joinLink
        self.code = code
        self.open = open
        self.total = total
        self.counts = counts
    }
}

/// Over a poll slide: while voting is open, the QR code and the six digits; after Show Result, bars in place of the list.
struct PollOverlay: View {
    let poll: StagePoll
    let question: String
    let options: [String]
    let scale: CGFloat

    var body: some View {
        ZStack {
            if let counts = poll.counts, counts.count == options.count {
                let most = max(1, counts.max() ?? 1)
                VStack(alignment: .leading, spacing: 26 * scale) {
                    Text(question).font(.system(size: 64 * scale, weight: .semibold))
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        VStack(alignment: .leading, spacing: 8 * scale) {
                            HStack {
                                Text(o).font(.system(size: 40 * scale))
                                Spacer()
                                Text(poll.total > 0 ? "\(Int((Double(counts[i]) / Double(poll.total) * 100).rounded())) %" : "0 %")
                                    .font(.system(size: 40 * scale, weight: .bold).monospacedDigit())
                            }
                            GeometryReader { g in
                                Capsule().fill(Color.accentColor)
                                    .frame(width: max(8 * scale, g.size.width * CGFloat(counts[i]) / CGFloat(most)))
                            }
                            .frame(height: 22 * scale)
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(120 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.92))
            } else if poll.open, let link = poll.joinLink, let qr = QRImage.make(link) {
                VStack(spacing: 12 * scale) {
                    Image(nsImage: qr).interpolation(.none).resizable().frame(width: 260 * scale, height: 260 * scale)
                        .padding(12 * scale).background(RoundedRectangle(cornerRadius: 14 * scale).fill(.white))
                    Text(poll.code.enumerated().map { $0.offset == 3 ? " \($0.element)" : "\($0.element)" }.joined())
                        .font(.system(size: 54 * scale, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                    Text("\(poll.total)").font(.system(size: 34 * scale, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                }
                .padding(60 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
    }
}

/// What the stage may show of the audience SMS: the number, and the current message with its answer.
public struct StageSMS: Equatable, Sendable {
    public var phone: String
    public var question: String?
    public var answer: String
    public init(phone: String, question: String?, answer: String) {
        self.phone = phone
        self.question = question
        self.answer = answer
    }
}

struct SMSOverlay: View {
    let sms: StageSMS
    let scale: CGFloat

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let q = sms.question {
                VStack(alignment: .leading, spacing: 14 * scale) {
                    Label(q, systemImage: "message.fill").font(.system(size: 36 * scale, weight: .semibold))
                    if !sms.answer.isEmpty {
                        Text(sms.answer).font(.system(size: 32 * scale)).foregroundStyle(.white.opacity(0.85))
                    }
                }
                .foregroundStyle(.white)
                .padding(30 * scale)
                .frame(maxWidth: 900 * scale, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22 * scale).fill(.black.opacity(0.72)))
                .padding(60 * scale)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(q)
            } else if !sms.phone.isEmpty {
                Label(sms.phone, systemImage: "message")
                    .font(.system(size: 28 * scale, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(48 * scale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .animation(.easeInOut(duration: 0.5), value: sms)
    }
}
