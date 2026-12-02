import DrommerCore
import SwiftUI

/// The discreet moving backgrounds (presenter-2 `shared/backgrounds.ts`): diffuse light that drifts for 72–113 s each
/// way and carries on between slides. Frozen when asked, on a black stage and with Reduce Motion.
public struct StageBackground: View {
    public var background: Background
    public var paused: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Calm Motion from the presenter counts as Reduce Motion on the stage.
    @Environment(\.stageCalm) private var calm
    private var reduceMotion: Bool { systemReduceMotion || calm }
    @Environment(\.stageBackgroundLayers) private var layers

    public init(background: Background, paused: Bool) {
        self.background = background
        self.paused = paused
    }

    public var body: some View {
        let palette = Self.palette(background.style)
        let still = paused || !background.moving || reduceMotion || background.style == .black
        if !still, layers {
            // Moving: Core Animation layers that the render server moves on its own. The TimelineView below ran every
            // window's SwiftUI layout at the display's rate while a talk was open (244 passes a second in each window,
            // 22 % CPU presenting; still, 0.8 % and one a second: e2e-present-idle 2026-11-30).
            MovingBackgroundLayers(base: palette.base, lights: palette.lights, strength: Double(background.intensity) / 100)
                .accessibilityHidden(true)
        } else {
            canvas(palette: palette, still: still)
        }
    }

    /// The same light drawn by SwiftUI: a still background, and anywhere layers can't be drawn (ImageRenderer).
    private func canvas(palette: Palette, still: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.base))
                guard background.style != .black else { return }
                let strength = Double(background.intensity) / 100
                for (i, colour) in palette.lights.enumerated() {
                    let (x, y) = Self.light(i, at: t)
                    let r = max(size.width, size.height) * Self.radius(i)
                    let centre = CGPoint(x: x * size.width, y: y * size.height)
                    let shading = GraphicsContext.Shading.radialGradient(
                        Gradient(colors: [colour.opacity(0.9 * strength), colour.opacity(0)]),
                        center: centre, startRadius: 0, endRadius: r)
                    g.fill(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: 2 * r, height: 2 * r)), with: shading)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// Where each light is at time `t` (seconds), as a fraction of the stage, and its radius as a fraction of the
    /// stage's longer side: the Canvas and the layers draw the same light.
    static let periods: [Double] = [72, 89, 113]
    static func light(_ i: Int, at t: Double) -> (x: Double, y: Double) {
        let p = periods[i % periods.count]
        return (0.5 + 0.38 * sin(2 * .pi * t / p + Double(i) * 2.1), 0.5 + 0.32 * cos(2 * .pi * t / (p * 1.3) + Double(i) * 1.3))
    }
    static func radius(_ i: Int) -> Double { 0.55 + 0.1 * Double(i) }

    struct Palette {
        var base: Color
        var lights: [Color]
    }

    static func palette(_ s: DrommerCore.BackgroundStyle) -> Palette {
        func c(_ hex: UInt32) -> Color { Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
        switch s {
        case .mist: return Palette(base: c(0x070B0D), lights: [c(0x5F8A7A), c(0x2C6E78), c(0x9DB7A5)])
        case .aurora: return Palette(base: c(0x05070D), lights: [c(0x2FD18C), c(0x7A4CE0), c(0x1F8F9E)])
        case .ocean: return Palette(base: c(0x03060F), lights: [c(0x123A7A), c(0x0E5C8C), c(0x2A2F8F)])
        case .dusk: return Palette(base: c(0x0A0608), lights: [c(0x6E2A5C), c(0xC07A2A), c(0x8C3A3A)])
        case .graphite: return Palette(base: c(0x08090A), lights: [c(0x3A3D42), c(0x2A2C30), c(0x4A4D52)])
        case .black: return Palette(base: .black, lights: [])
        }
    }
}
