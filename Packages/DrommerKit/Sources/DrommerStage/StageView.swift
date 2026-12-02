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
    /// The stage's accent, Nattblå, part of the talk's design (not the app's chrome, whose AccentColor asset is the
    /// darker fill for system controls).
    public static let accent = Color(.sRGB, red: 0x5B / 255.0, green: 0x8C / 255.0, blue: 0xFF / 255.0)
    /// The live insight's emphasized words: Nattblå lifted so it reads on the stage's own blue backgrounds, as
    /// presenter-2's lime did on its dark stage.
    static let insightEmphasis = Color(.sRGB, red: 0xA9 / 255.0, green: 0xC3 / 255.0, blue: 0xFF / 255.0)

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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Calm Motion from the presenter counts as Reduce Motion on the stage.
    @Environment(\.stageCalm) private var calm
    private var reduceMotion: Bool { systemReduceMotion || calm || stage.calm }
    /// The scene leaving while the next one enters (every effect but Morph runs on two layers driven by one progress).
    @State private var outgoing: Outgoing?
    @State private var shown: Outgoing?
    @State private var progress: Double = 1
    @State private var running: TransitionStyle = .dissolve
    @State private var direction: Double = 1
    @State private var swirl: (from: ParticleGrid, to: ParticleGrid)?

    struct Outgoing: Equatable {
        var slide: StageSlide
        var step: Int
        var videoPlaying: Bool
    }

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
                if morphing || reduceMotion {
                    if let slide = stage.slide {
                        SlideScene(slide: slide, step: stage.step, media: media, player: player, compact: compact,
                                   videoPlaying: stage.videoPlaying, scale: scale, morph: morphing ? morph : nil, terminalStartedAt: stage.terminalStartedAt,
                                   pollRevealed: poll?.counts != nil)
                            .id(stage.step)
                            .transition(reduceMotion ? .identity : .opacity)
                    }
                } else {
                    if let o = outgoing {
                        SlideScene(slide: o.slide, step: o.step, media: media, player: player, compact: compact,
                                   videoPlaying: o.videoPlaying, scale: scale, morph: nil)
                            .modifier(StageExit(effect: running, progress: progress, direction: direction, size: geo.size, scale: scale))
                            .id("out-\(o.step)")
                            .transition(.identity)
                            .allowsHitTesting(false)
                    }
                    if let slide = stage.slide {
                        SlideScene(slide: slide, step: stage.step, media: media, player: player, compact: compact,
                                   videoPlaying: stage.videoPlaying, scale: scale, morph: nil, terminalStartedAt: stage.terminalStartedAt,
                                   pollRevealed: poll?.counts != nil)
                            .modifier(StageEntrance(effect: outgoing == nil ? .dissolve : running, progress: outgoing == nil ? 1 : progress,
                                                    direction: direction, size: geo.size, scale: scale))
                            .id(stage.step)
                            .transition(outgoing == nil ? .opacity : .identity)
                    }
                    if outgoing != nil, running == .particles, let swirl {
                        ParticleSwirl(progress: progress, direction: direction, from: swirl.from, to: swirl.to)
                            .allowsHitTesting(false)
                    }
                    if outgoing != nil, running == .prism {
                        PrismLight(progress: progress, direction: direction, size: geo.size).allowsHitTesting(false)
                    }
                }
                if let poll, case .poll(let question, let options)? = stage.slide?.media {
                    PollOverlay(poll: poll, question: question, options: options, scale: scale)
                        .transition(.opacity)
                }
                if !stage.insight.isEmpty {
                    AnimatedInsight(text: stage.insight, kind: stage.insightKind, size: (stage.slide?.media == nil ? 110 : 64) * scale, motion: !reduceMotion)
                        .shadow(color: .black.opacity(0.7), radius: 18 * scale)
                        .padding(.horizontal, 140 * scale)
                        .frame(maxHeight: .infinity, alignment: stage.slide?.media == nil ? .center : .bottom)
                        .padding(.bottom, 90 * scale)
                        .transition(.opacity)
                        .id("insight-\(stage.insight)")
                }
                if let sms { SMSOverlay(sms: sms, scale: scale) }
                if let timer = stage.timer {
                    // Above the number to text when that is in the same corner.
                    StageTimerBadge(timer: timer, scale: scale)
                        .padding(.bottom, sms.map { $0.question == nil && !$0.phone.isEmpty } == true ? 90 * scale : 0)
                        .transition(.opacity)
                }
                if let started = stage.glitchStartedAt {
                    GlitchOverlay(startedAt: started, reduceMotion: reduceMotion).allowsHitTesting(false)
                }
                Color.black.opacity(stage.blackout ? 1 : 0)
                    .animation(.easeInOut(duration: 0.4), value: stage.blackout)
                    .allowsHitTesting(false)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .environment(\.stageCalm, calm || stage.calm)
        }
        .background(Color.black)
        .onAppear { shown = stage.slide.map { Outgoing(slide: $0, step: stage.step, videoPlaying: stage.videoPlaying) } }
        .onChange(of: stage.step) { old, new in
            let next = stage.slide.map { Outgoing(slide: $0, step: new, videoPlaying: stage.videoPlaying) }
            defer { shown = next }
            guard !morphing, !reduceMotion, let leaving = shown, leaving.step != new else { return }
            running = transition == .auto ? .dissolve : transition
            swirl = nil
            let filmOrPage = [leaving.slide.media, next?.slide.media].contains { if case .video? = $0 { true } else if case .web? = $0 { true } else { false } }
            if running == .particles, filmOrPage { running = .dissolve }
            if running == .particles {
                // Sampled at the grid's own size; a scene that can't be drawn this way (a film, a page) gets Dream Light.
                let small = { (o: Outgoing) in SlideScene(slide: o.slide, step: o.step, media: media, player: player, compact: true,
                                                         videoPlaying: false, scale: CGFloat(ParticleGrid.columns) / 1920, morph: nil) }
                if let next, let a = ParticleGrid.sample(small(leaving)), let b = ParticleGrid.sample(small(next)) { swirl = (a, b) } else { running = .dissolve }
            }
            direction = new < old ? -1 : 1
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) {
                outgoing = leaving
                progress = 0
            }
            // The next frame, so the scenes are on screen at 0 before they move.
            DispatchQueue.main.async {
                withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: Self.duration(running))) {
                    progress = 1
                } completion: {
                    if progress == 1 { outgoing = nil }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    var morphing: Bool { transition == .morph && !reduceMotion }

    /// How long an entrance takes: big changes 500–900 ms (VISION), Dream Light a long breath.
    public static func duration(_ t: TransitionStyle) -> Double {
        switch t {
        case .morph, .auto: 0.75
        // presenter-2's code runs these 1050 ms; its VISION asks 500–900 ms for big changes, and VISION wins.
        case .dissolve, .glide, .portal, .prism, .cinema, .particles: 0.9
        }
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
    var terminalStartedAt: Date? = nil
    /// A poll slide whose result is on the stage: the slide steps aside, so the result stands alone over the talk's
    /// background (the result's card at 92 % black let the question and the list show through as ghosts; Anders's
    /// film, 2026-11-28).
    var pollRevealed = false
    var isPoll: Bool { if case .poll = slide.media { true } else { false } }
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.stageCalm) private var calm

    var hasVisual: Bool {
        switch slide.media {
        case .image, .video, .web, .terminal, .poll: true
        case .link, nil: false
        }
    }

    var body: some View {
        ZStack {
            if let film = slide.backgroundFilm.flatMap(media.url) {
                // Still with Reduce Motion or Calm Motion (presenter-2 stops it when motion is off): its first frame stays.
                BackgroundFilm(url: film, playing: !(systemReduceMotion || calm)).opacity(0.55)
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
        .opacity(pollRevealed && isPoll ? 0 : 1)
        .animation(.easeInOut(duration: 0.4), value: pollRevealed)
    }

    @ViewBuilder var visual: some View {
        let fill: ContentMode = slide.fullscreenMedia ? .fill : .fit
        switch slide.media {
        case .image(let asset):
            if let url = media.url(asset), let image = ImageCache.image(url) {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: fill)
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
                if let cues = slide.captions, !cues.isEmpty {
                    CaptionOverlay(player: player, cues: cues, scale: scale)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .web(let address):
            if compact || URL(string: address) == nil {
                Label(address, systemImage: "globe").font(.system(size: 40 * scale)).foregroundStyle(.white.opacity(0.7))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                WebSlide(url: URL(string: address)!, scale: scale).clipShape(RoundedRectangle(cornerRadius: 12 * scale))
            }
        case .terminal(let prompt, let thinking, _):
            TerminalScene(prompt: prompt, thinking: thinking, startedAt: terminalStartedAt, preview: compact && terminalStartedAt == nil, scale: scale)
        case .poll(let question, let options):
            VStack(alignment: .leading, spacing: 24 * scale) {
                Text(question).font(.system(size: 64 * scale, weight: .semibold))
                ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                    HStack(spacing: 24 * scale) {
                        // The lifted accent, as the insight's emphasis: Nattblå itself gave 2.75 : 1 on the ocean background
                        // (the contrast run, 2026-12-01); with the title's shadow, readable on every background.
                        Text(String(UnicodeScalar(UInt8(65 + i)))).font(.system(size: 44 * scale, weight: .bold)).foregroundStyle(StageView.insightEmphasis)
                            .shadow(color: .black.opacity(0.6), radius: 44 * scale * 0.15)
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
            if !accent.isEmpty { Text(accent).foregroundStyle(StageView.accent) }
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
    @Environment(\.stageWords) private var words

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
                                Text((poll.total > 0 ? Double(counts[i]) / Double(poll.total) : 0).formatted(.percent.precision(.fractionLength(0))))
                                    .font(.system(size: 40 * scale, weight: .bold).monospacedDigit())
                            }
                            GeometryReader { g in
                                Capsule().fill(StageView.accent)
                                    .frame(width: max(8 * scale, g.size.width * CGFloat(counts[i]) / CGFloat(most)))
                            }
                            .frame(height: 22 * scale)
                        }
                    }
                }
                .foregroundStyle(.white)
                .padding(120 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else if poll.open, let link = poll.joinLink, let qr = QRImage.make(link) {
                VStack(spacing: 12 * scale) {
                    Image(nsImage: qr).interpolation(.none).resizable().frame(width: 260 * scale, height: 260 * scale)
                        .padding(12 * scale).background(RoundedRectangle(cornerRadius: 14 * scale).fill(.white))
                        .accessibilityLabel(Text(verbatim: link))
                    Text(poll.code.enumerated().map { $0.offset == 3 ? " \($0.element)" : "\($0.element)" }.joined())
                        .font(.system(size: 54 * scale, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        .speechSpellsOutCharacters()
                    Text(verbatim: "\(poll.total)").font(.system(size: 34 * scale, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                        .accessibilityLabel(Text(verbatim: words.votes(poll.total)))
                }
                .padding(28 * scale)
                // A plate, so the code and the count read over a bright picture or film.
                .background(RoundedRectangle(cornerRadius: 22 * scale).fill(.black.opacity(0.6)))
                .padding(32 * scale)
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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Calm Motion from the presenter counts as Reduce Motion on the stage.
    @Environment(\.stageCalm) private var calm
    private var reduceMotion: Bool { systemReduceMotion || calm }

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
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .id(q)
            } else if !sms.phone.isEmpty {
                Label(sms.phone, systemImage: "message")
                    .font(.system(size: 28 * scale, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 20 * scale).padding(.vertical, 12 * scale)
                    .background(Capsule().fill(.black.opacity(0.6)))
                    .padding(40 * scale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .animation(.easeInOut(duration: reduceMotion ? 0.2 : 0.5), value: sms)
    }
}

/// The talk's time for the audience, when the presenter shows it (presenter-2 `AudienceTimer`): minutes and seconds,
/// the planned length after a slash, a pause sign while stopped, and a warm colour once past the planned length.
/// Numbers only, so the stage needs no words for it.
struct StageTimerBadge: View {
    let timer: StageTimer
    let scale: CGFloat
    /// Past the planned time: presenter-2's warm red, 5.4 : 1 even where the badge sits on a white picture (white text 9.2).
    static let over = Color(.sRGB, red: 0xFF / 255.0, green: 0xB4 / 255.0, blue: 0xA3 / 255.0)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let t = Int(timer.seconds(at: ctx.date))
            HStack(spacing: 10 * scale) {
                if timer.runningSince == nil { Image(systemName: "pause.fill").font(.system(size: 22 * scale)) }
                Text(verbatim: Self.clock(t)).foregroundStyle(timer.over(at: ctx.date) ? Self.over : .white)
                if timer.plannedMinutes > 0 {
                    // 0.75 white on the badge: 6 : 1 even where the badge sits on a white picture.
                    Text(verbatim: "/ " + Self.clock(timer.plannedMinutes * 60)).foregroundStyle(.white.opacity(0.75))
                }
            }
            .font(.system(size: 30 * scale, weight: .semibold, design: .monospaced).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 18 * scale).padding(.vertical, 10 * scale)
            .background(RoundedRectangle(cornerRadius: 12 * scale).fill(.black.opacity(0.72)))
        }
        .padding(40 * scale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .allowsHitTesting(false)
    }

    /// "4:07", "62:30": minutes and seconds, as presenter-2's stage and the presenter's own timer show it.
    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)"
    }
}

/// The easter egg (presenter-2 `glitch.ts`), without its sound: the picture corrupts, a red eye watches, and the talk
/// comes back. Reduce Motion keeps the colours and the eye, without jitter or flicker. The full effect is phase 6's.
struct GlitchOverlay: View {
    let startedAt: Date
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: false)) { context in
            let t = context.date.timeIntervalSince(startedAt)
            let phase = Glitch.phase(t)
            Canvas { g, size in
                draw(phase, t: t, in: &g, size: size)
            }
        }
    }

    /// The same numbers for the same tick, so a frame doesn't shimmer when redrawn.
    func noise(_ a: Int, _ b: Int) -> Double {
        var x = UInt64(bitPattern: Int64(a &* 73_856_093 ^ b &* 19_349_663))
        x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }

    func draw(_ phase: Glitch.Phase, t: TimeInterval, in g: inout GraphicsContext, size: CGSize) {
        // At most three changes a second, and at most one flash a second (Glitch, photosensitive viewers).
        let tick = reduceMotion ? 0 : Glitch.tick(t)
        let strength: Double = switch phase {
        case .subtle: 0.15
        case .code: 0.35
        case .corrupt: 0.6
        case .surge: 0.9
        case .orb, .recovery, .done: 0
        }
        if strength > 0 {
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red.opacity(strength * 0.3)))
            // Torn bands across the picture.
            let bands = Int(4 + strength * 18)
            for i in 0..<bands where noise(tick, i) < strength || reduceMotion {
                let y = noise(tick, i + 100) * size.height
                let h = (2 + noise(tick, i + 200) * 30 * strength) * size.height / 1080
                let dx = reduceMotion ? 0 : (noise(tick, i + 300) - 0.5) * 120 * strength
                let colour: Color = noise(tick, i + 400) < 0.5 ? .red : .cyan
                g.fill(Path(CGRect(x: dx, y: y, width: size.width, height: h)), with: .color(colour.opacity(0.35 * strength)))
            }
            // Scanlines.
            let step = max(3, size.height / 270)
            var y: CGFloat = 0
            while y < size.height {
                g.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.25 * strength)))
                y += step
            }
            if !reduceMotion, Glitch.flash(t) {
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.2)))
            }
        }
        if phase == .orb || phase == .recovery {
            let fade = phase == .recovery ? max(0, 1 - (t - Glitch.recoveryAt) / (Glitch.duration - Glitch.recoveryAt)) : min(1, (t - Glitch.orbAt) / 1.2)
            g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.96 * fade)))
            let pulse = reduceMotion ? 1 : 0.8 + 0.2 * sin(t * 2.2)
            let r = size.height * 0.09 * pulse
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let glow = Path(ellipseIn: CGRect(x: c.x - r * 3, y: c.y - r * 3, width: r * 6, height: r * 6))
            g.fill(glow, with: .radialGradient(Gradient(colors: [.red.opacity(0.55 * fade), .clear]), center: c, startRadius: r * 0.5, endRadius: r * 3))
            let eye = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            g.fill(eye, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.85, blue: 0.6).opacity(fade), .red.opacity(fade), Color(red: 0.3, green: 0, blue: 0).opacity(fade)]),
                                              center: c, startRadius: 0, endRadius: r))
        }
    }
}

/// The words the stage itself may show, from the app's catalog (the stage has no words of its own).
public struct StageWords: Sendable, Equatable {
    public var thinking: String
    /// "1 vote", "2 votes" in the user's language, for VoiceOver in the presenter's preview of a poll (the app's
    /// catalog has the plural forms; COMFORT 20).
    public var votes: @Sendable (Int) -> String
    /// The language the words are in: two StageWords are the same when their texts and language are.
    public var language: String
    public init(thinking: String, language: String = "", votes: @escaping @Sendable (Int) -> String = { String($0) }) {
        self.thinking = thinking; self.language = language; self.votes = votes
    }
    public static func == (a: StageWords, b: StageWords) -> Bool { a.thinking == b.thinking && a.language == b.language }
}

extension EnvironmentValues {
    @Entry public var stageWords = StageWords(thinking: "")
    /// Calm Motion is on for this talk: the stage's views move as with Reduce Motion.
    @Entry public var stageCalm = false
}

/// The terminal intro (presenter-2 `TerminalIntro`): green phosphor, a chevron, the prompt typed 50 ms a letter with
/// its highlights, a blinking cursor, then "Thinking" with counting dots. Reduce Motion shows whole lines on the same
/// timeline, without the blink or the sweep. Before it starts it waits empty with its cursor.
struct TerminalScene: View {
    let prompt: String
    let thinking: Bool
    let startedAt: Date?
    let preview: Bool
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Calm Motion from the presenter counts as Reduce Motion on the stage.
    @Environment(\.stageCalm) private var calm
    private var reduceMotion: Bool { systemReduceMotion || calm }
    @Environment(\.stageWords) private var words

    static let green = Color(red: 0.55, green: 1, blue: 0.68)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: startedAt == nil)) { context in
            let elapsed = startedAt.map { context.date.timeIntervalSince($0) } ?? 0
            let formatted = Terminal.formatted(prompt)
            let frame = Terminal.frame(prompt, elapsed: elapsed, thinking: thinking)
            let all = Array(formatted.text)
            let shown: Int = {
                if preview { return all.count }
                guard reduceMotion else { return frame.typed }
                // Whole lines: up to the end of the line being typed.
                if let end = all[min(frame.typed, all.count)...].firstIndex(of: "\n") { return end }
                return all.count
            }()
            let cursorOn = !frame.thinking && (reduceMotion || Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0)
            ZStack(alignment: .topLeading) {
                Color.black
                VStack(alignment: .leading, spacing: 18 * scale) {
                    let cursor = Text(verbatim: cursorOn ? "█" : " ").foregroundColor(Self.green)
                    Text("\(text(formatted.segments, shown: shown))\(cursor)")
                        // Read as the words typed so far, not "greater than … full block".
                        .accessibilityLabel(Text(verbatim: String(formatted.segments.map(\.text).joined().prefix(shown))))
                    Text(words.thinking + String(repeating: ".", count: Int(elapsed / 0.5) % 4))
                        .foregroundStyle(Self.green.opacity(0.8))
                        .opacity(frame.thinking ? 1 : 0)
                        .accessibilityHidden(!frame.thinking)
                }
                .font(.system(size: 64 * scale, weight: .medium, design: .monospaced))
                .shadow(color: Self.green.opacity(0.5), radius: 8 * scale)
                .padding(.horizontal, 160 * scale)
                .padding(.vertical, 140 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                // Scanlines.
                Canvas { g, size in
                    var y: CGFloat = 0
                    while y < size.height {
                        g.fill(Path(CGRect(x: 0, y: y + 3 * scale, width: size.width, height: max(1, scale))), with: .color(.black.opacity(0.35)))
                        y += 4 * max(scale, 0.25)
                    }
                }
                .allowsHitTesting(false)
                if !reduceMotion {
                    let sweep = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) / 12
                    LinearGradient(colors: [.clear, Self.green.opacity(0.06), .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 300 * scale)
                        .offset(y: (sweep * 1.4 - 0.2) * 1080 * scale)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
        }
    }

    func text(_ segments: [Terminal.Segment], shown: Int) -> Text {
        var left = shown
        var out = Text(verbatim: "> ").foregroundColor(Color(red: 0.71, green: 1, blue: 0.8))
        for seg in segments where left > 0 {
            let part = String(seg.text.prefix(left))
            left -= part.count
            let next = (seg.highlighted
                ? Text(verbatim: part).foregroundColor(Color(red: 1, green: 0.94, blue: 0.66)).underline(color: Color(red: 1, green: 0.84, blue: 0.37).opacity(0.5))
                : Text(verbatim: part).foregroundColor(Self.green))
            out = Text("\(out)\(next)")
        }
        return out
    }
}

/// A film's captions, drawn over it in time with the player (presenter-2: a layer, never burned in).
struct CaptionOverlay: View {
    let player: StagePlayer
    let cues: [Cue]
    let scale: CGFloat

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let t = player.player.currentTime().seconds
            if t.isFinite, let cue = Captions.active(cues, at: t) {
                Text(cue.text)
                    .font(.system(size: 44 * scale, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22 * scale).padding(.vertical, 10 * scale)
                    .background(RoundedRectangle(cornerRadius: 10 * scale).fill(.black.opacity(0.62)))
                    .padding(.bottom, 70 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .id(cue.start)
            }
        }
        .allowsHitTesting(false)
    }
}
