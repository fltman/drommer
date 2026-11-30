import DrommerCore
import SwiftUI

// presenter-2's entrances (`src/StageTransition.tsx`), as two layers driven by one progress (0 → 1): the scene
// leaving and the scene entering. `direction` is 1 forward, −1 back. Sizes are the stage's own points.

/// The scene leaving.
struct StageExit: ViewModifier, Animatable {
    var effect: TransitionStyle
    var progress: Double
    var direction: Double
    var size: CGSize
    var scale: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = progress
        switch effect {
        case .glide:
            content.scaleEffect(1 - 0.06 * p).offset(x: -direction * 0.24 * size.width * p).opacity(1 - p)
        case .portal:
            content.scaleEffect(1 - 0.06 * p).brightness(-0.45 * p)
        case .prism:
            content.scaleEffect(1 + 0.035 * p).offset(x: -direction * 0.07 * size.width * p).opacity(1 - 0.5 * p)
        case .cinema:
            content.scaleEffect(1 + 0.07 * p).brightness(-0.5 * p)
        case .particles:   // the swirl carries it; the scene itself only at the very start
            content.opacity(1 - ParticleSwirl.smooth(0, 0.12, p))
        default:   // Dream Light
            content.scaleEffect(1 + 0.035 * p).blur(radius: 10 * scale * p).opacity(1 - p)
        }
    }
}

/// The scene entering.
struct StageEntrance: ViewModifier, Animatable {
    var effect: TransitionStyle
    var progress: Double
    var direction: Double
    var size: CGSize
    var scale: CGFloat

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let p = progress, q = 1 - progress
        switch effect {
        case .glide:
            content.scaleEffect(1 + 0.08 * q).offset(x: direction * 0.65 * size.width * q).opacity(p)
        case .portal:
            // CSS circle(76%): a percentage of the diagonal over √2.
            let radius = 0.76 * (size.width * size.width + size.height * size.height).squareRoot() / 2.squareRoot() * p
            content.scaleEffect(1 + 0.14 * q)
                .mask(Circle().frame(width: 2 * radius, height: 2 * radius).frame(width: size.width, height: size.height))
        case .prism:
            content.offset(x: direction * 0.08 * size.width * q).mask(PrismCut(progress: p, direction: direction))
        case .cinema:
            content.scaleEffect(1 + 0.07 * q)
                .mask(Rectangle().frame(width: size.width, height: size.height * p).frame(width: size.width, height: size.height))
        case .particles:
            content.opacity(ParticleSwirl.smooth(0.88, 1, p))
        default:   // Dream Light
            content.scaleEffect(1 + 0.025 * q).blur(radius: 10 * scale * q).opacity(p)
        }
    }
}

/// Prism's diagonal cut: from a sliver at the leading edge, through a slant at 40 %, to the full picture.
struct PrismCut: Shape {
    var progress: Double
    var direction: Double

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in r: CGRect) -> Path {
        // Corner x positions (fractions) for top-left, top-right, bottom-right, bottom-left at 0, 0.4 and 1.
        let forward: [[Double]] = [[0, 0, 0, 0], [0, 0.75, 0.45, 0], [0, 1, 1, 0]]
        let back: [[Double]] = [[1, 1, 1, 1], [0.55, 1, 1, 0.25], [0, 1, 1, 0]]
        let k = direction > 0 ? forward : back
        let (a, b, t) = progress < 0.4 ? (k[0], k[1], progress / 0.4) : (k[1], k[2], (progress - 0.4) / 0.6)
        let x = (0..<4).map { (a[$0] + (b[$0] - a[$0]) * t) * r.width }
        var path = Path()
        path.move(to: CGPoint(x: x[0], y: 0))
        path.addLine(to: CGPoint(x: x[1], y: 0))
        path.addLine(to: CGPoint(x: x[2], y: r.height))
        path.addLine(to: CGPoint(x: x[3], y: r.height))
        path.closeSubpath()
        return path
    }
}

/// Prism's sweep of light across the cut.
struct PrismLight: View, Animatable {
    var progress: Double
    var direction: Double
    var size: CGSize

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let p = progress
        let opacity = p < 0.25 ? 0.6 * p / 0.25 : 0.6 * (1 - (p - 0.25) / 0.75)
        LinearGradient(colors: [.clear, .white.opacity(0.9), Color(red: 0.6, green: 0.8, blue: 1).opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: size.width * 0.35, height: size.height * 1.4)
            .rotationEffect(.degrees(-20))
            .offset(x: (direction * (2 * p - 1)) * 1.1 * size.width)
            .opacity(opacity)
            .blendMode(.screen)
            .frame(width: size.width, height: size.height)
    }
}

/// Particle Swirl (presenter-2 `particles`, done there in WebGL): both scenes are sampled into a grid of colours; the
/// grid bursts out in a turning swirl with depth and gathers again into the next scene, its colours crossing over on
/// the way. The scenes themselves are shown only at the very start and end, so it begins and ends on the pictures.
struct ParticleGrid: Equatable, @unchecked Sendable {
    static let columns = 96, rows = 54
    /// RGBA per cell, premultiplied, 0…1.
    var cells: [SIMD4<Float>]

    /// A view rendered small and read back; nil when it can't be (then Dream Light runs instead).
    @MainActor
    static func sample<V: View>(_ view: V) -> ParticleGrid? {
        let r = ImageRenderer(content: view.frame(width: CGFloat(columns), height: CGFloat(rows)).environment(\.stageBackgroundLayers, false))
        r.scale = 1
        guard let cg = r.cgImage else { return nil }
        var bytes = [UInt8](repeating: 0, count: columns * rows * 4)
        guard let ctx = CGContext(data: &bytes, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: columns, height: rows))
        var cells = [SIMD4<Float>](repeating: .zero, count: columns * rows)
        for i in 0..<(columns * rows) {
            // CGContext rows run bottom-up; the grid runs top-down.
            let y = rows - 1 - i / columns, x = i % columns
            let o = (y * columns + x) * 4
            cells[i] = SIMD4(Float(bytes[o]), Float(bytes[o + 1]), Float(bytes[o + 2]), Float(bytes[o + 3])) / 255
        }
        return ParticleGrid(cells: cells)
    }
}

/// Calm enough never to flash (FLASH-AND-STOP-REVIEW F2; WCAG 2.3.1). Measured at the build turn, the swirl flashed 11
/// times a second between hard pictures (text, a chessboard, stripes): light and dark particles swept past each
/// point, and the dark stage showed between them as they spread. So the particles fly over a field in the pair's
/// mean colour (the gaps show that, not the stage), and each particle's colour is drawn towards that mean, in linear
/// light, until no two differ by 10 % luminance or more (or by WCAG's red threshold). The hues stay where the
/// luminance allows; black-and-white pictures swirl in greys. A point then changes only going into the swirl and
/// coming out of it: at most two flashes in the whole transition (SwirlFlashTests).
extension ParticleGrid {
    /// The most any particle may differ from the field: half of WCAG's 10 % luminance (two particles then differ by
    /// under 10 %); and for saturated red, a spread of twice this, under 20 / 320 with a margin.
    static let calmLuminance: Float = 0.04, calmRedness: Float = 0.025

    static func calmed(_ a: ParticleGrid, _ b: ParticleGrid) -> (from: ParticleGrid, to: ParticleGrid, field: SIMD4<Float>) {
        func lin(_ c: Float) -> Float { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func srgb(_ c: Float) -> Float { let x = min(1, max(0, c)); return x <= 0.0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - 0.055 }
        func linear(_ c: SIMD4<Float>) -> SIMD3<Float>? {
            guard c.w > 0.02 else { return nil }
            let u = SIMD3(c.x, c.y, c.z) / c.w
            return SIMD3(lin(u.x), lin(u.y), lin(u.z))
        }
        func luminance(_ v: SIMD3<Float>) -> Float { 0.2126 * v.x + 0.7152 * v.y + 0.0722 * v.z }
        // WCAG's red: (R − G − B) where red is saturated (R / (R + G + B) ≥ 0.8), else nothing; counted here from 0.78,
        // so a calmed red never sits on the line where rounding could tip it over.
        func redness(_ v: SIMD3<Float>) -> Float {
            let sum = v.x + v.y + v.z
            return sum > 0 && v.x / sum >= 0.78 ? max(0, v.x - v.y - v.z) : 0
        }
        var sum = SIMD3<Float>(0, 0, 0), weight: Float = 0
        let colours = (a.cells + b.cells).compactMap { c -> (SIMD3<Float>, Float)? in linear(c).map { ($0, c.w) } }
        for (l, w) in colours { sum += l * w; weight += w }
        guard weight > 0 else { return (a, b, SIMD4(0, 0, 0, 1)) }
        let m = sum / weight
        // Luminance scales exactly with k (it is linear in linear light): no particle further than calmLuminance from
        // the field.
        let devL = colours.reduce(Float(0)) { max($0, abs(luminance($1.0) - luminance(m))) }
        var k = min(1, devL > 0 ? calmLuminance / devL : 1)
        // Red: the spread of redness among the particles and the field (where saturation can switch on or off), the
        // largest k that keeps it under twice calmRedness, found by halving.
        func redSpread(_ k: Float) -> Float {
            var lo = redness(m), hi = redness(m)
            for (l, _) in colours { let r = redness(m + (l - m) * k); lo = min(lo, r); hi = max(hi, r) }
            return hi - lo
        }
        if redSpread(k) >= 2 * calmRedness {
            var lo: Float = 0, hi = k
            for _ in 0..<14 { let mid = (lo + hi) / 2; if redSpread(mid) < 2 * calmRedness { lo = mid } else { hi = mid } }
            k = lo
        }
        func calm(_ g: ParticleGrid) -> ParticleGrid {
            ParticleGrid(cells: g.cells.map { c in
                guard let l = linear(c) else { return c }
                let v = m + (l - m) * k
                return SIMD4(srgb(v.x) * c.w, srgb(v.y) * c.w, srgb(v.z) * c.w, c.w)
            })
        }
        return (calm(a), calm(b), SIMD4(srgb(m.x), srgb(m.y), srgb(m.z), 1))
    }
}

struct ParticleSwirl: View, Animatable {
    var progress: Double
    var direction: Double
    var from: ParticleGrid
    var to: ParticleGrid
    /// The calm field under the particles: the pair's mean colour (sRGB, opaque).
    var field: SIMD4<Float>

    init(progress: Double, direction: Double, from: ParticleGrid, to: ParticleGrid) {
        self.progress = progress
        self.direction = direction
        (self.from, self.to, field) = ParticleGrid.calmed(from, to)
    }

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    var body: some View {
        Canvas { g, size in
            let p = progress
            let burst = sin(.pi * p)                       // 0 → 1 → 0
            let mix = Self.smooth(0.35, 0.65, p)           // colours cross in the middle
            let visible = min(1, p / 0.08, (1 - p) / 0.08)
            guard visible > 0 else { return }
            g.fill(Path(CGRect(origin: .zero, size: size)),
                   with: .color(Color(.sRGB, red: Double(field.x), green: Double(field.y), blue: Double(field.z), opacity: visible)))
            let cw = size.width / CGFloat(ParticleGrid.columns), ch = size.height / CGFloat(ParticleGrid.rows)
            let cx = size.width / 2, cy = size.height / 2
            let turn = direction * 2.4 * burst + direction * .pi * 2 * Self.smooth(0, 1, p) * 0.25
            for row in 0..<ParticleGrid.rows {
                for col in 0..<ParticleGrid.columns {
                    let i = row * ParticleGrid.columns + col
                    let a = from.cells[i], b = to.cells[i]
                    let c = a + (b - a) * Float(mix)
                    guard c.w > 0.02 else { continue }
                    // Every particle its own lift and depth, from its place (no randomness between frames).
                    let seed = Double((i &* 2_654_435_761) % 1000) / 1000
                    let x0 = (CGFloat(col) + 0.5) * cw - cx, y0 = (CGFloat(row) + 0.5) * ch - cy
                    let r = (x0 * x0 + y0 * y0).squareRoot()
                    let angle = atan2(y0, x0) + turn * (0.6 + 0.8 * seed)
                    let out = 1 + burst * (0.35 + 0.9 * seed)
                    let depth = 1 + burst * (seed - 0.3) * 1.6
                    let x = cx + cos(angle) * r * out * depth, y = cy + sin(angle) * r * out * depth - burst * 40 * (seed - 0.5)
                    let s = max(cw, ch) * (1 + 0.8 * burst * seed) * depth
                    let alpha = Double(c.w) * visible
                    let colour = Color(.sRGB, red: Double(c.x / max(c.w, 0.001)), green: Double(c.y / max(c.w, 0.001)), blue: Double(c.z / max(c.w, 0.001)), opacity: alpha)
                    g.fill(Path(CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s)), with: .color(colour))
                }
            }
        }
    }
}
