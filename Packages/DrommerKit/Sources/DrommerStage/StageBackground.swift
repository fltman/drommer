import DrommerCore
import SwiftUI

/// The discreet moving backgrounds (presenter-2 `shared/backgrounds.ts`): diffuse light that drifts for 72–113 s each
/// way and carries on between slides. Frozen when asked, on a black stage and with Reduce Motion.
public struct StageBackground: View {
    public var background: Background
    public var paused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(background: Background, paused: Bool) {
        self.background = background
        self.paused = paused
    }

    public var body: some View {
        let palette = Self.palette(background.style)
        let still = paused || !background.moving || reduceMotion || background.style == .black
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { context in
            let t = still ? 0 : context.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(palette.base))
                guard background.style != .black else { return }
                let strength = Double(background.intensity) / 100
                let periods: [Double] = [72, 89, 113]
                for (i, colour) in palette.lights.enumerated() {
                    let p = periods[i % periods.count]
                    let x = 0.5 + 0.38 * sin(2 * .pi * t / p + Double(i) * 2.1)
                    let y = 0.5 + 0.32 * cos(2 * .pi * t / (p * 1.3) + Double(i) * 1.3)
                    let r = max(size.width, size.height) * (0.55 + 0.1 * Double(i))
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
