import AppKit
import QuartzCore
import SwiftUI

extension EnvironmentValues {
    /// Whether a moving background may be drawn with Core Animation layers (the app's windows), or must be drawn by
    /// SwiftUI (ImageRenderer can't draw an AppKit view: the flash tests' sampler and the swirl's snapshot).
    @Entry public var stageBackgroundLayers: Bool = true
}

/// The moving background as layers: the base colour and one radial light per colour, each drifting on the same path as
/// the Canvas (StageBackground.light) through two keyframe animations (across and down) that repeat for ever. The render
/// server moves them; the main thread does nothing between changes, and no SwiftUI layout runs for it. Every window
/// shows the same phase: the animations start where the clock (seconds since the reference date) puts each light.
struct MovingBackgroundLayers: NSViewRepresentable {
    let base: Color
    let lights: [Color]
    let strength: Double

    func makeNSView(context: Context) -> MovingBackgroundView { MovingBackgroundView() }

    func updateNSView(_ view: MovingBackgroundView, context: Context) {
        view.set(base: NSColor(base).cgColor, lights: lights.map { NSColor($0).cgColor }, strength: strength)
    }
}

final class MovingBackgroundView: NSView {
    private var base: CGColor = .black
    private var lights: [CGColor] = []
    private var strength = 0.0
    private var laidOut: CGSize = .zero
    private var lightLayers: [CAGradientLayer] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("not from a nib") }
    override var isFlipped: Bool { true }

    func set(base: CGColor, lights: [CGColor], strength: Double) {
        guard base != self.base || lights != self.lights || strength != self.strength else { return }
        self.base = base
        self.lights = lights
        self.strength = strength
        laidOut = .zero   // build again at the next layout
        needsLayout = true
    }

    override func layout() {
        super.layout()
        guard let root = layer, bounds.size != laidOut, bounds.width > 0, bounds.height > 0 else { return }
        laidOut = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.backgroundColor = base
        lightLayers.forEach { $0.removeFromSuperlayer() }
        lightLayers = lights.enumerated().map { i, colour in light(i, colour: colour, in: bounds.size) }
        lightLayers.forEach { root.addSublayer($0) }
        CATransaction.commit()
    }

    private func light(_ i: Int, colour: CGColor, in size: CGSize) -> CAGradientLayer {
        let l = CAGradientLayer()
        l.type = .radial
        l.startPoint = CGPoint(x: 0.5, y: 0.5)
        l.endPoint = CGPoint(x: 1, y: 1)
        l.colors = [colour.copy(alpha: 0.9 * strength) ?? colour, colour.copy(alpha: 0) ?? colour]
        let r = max(size.width, size.height) * StageBackground.radius(i)
        l.bounds = CGRect(x: 0, y: 0, width: 2 * r, height: 2 * r)
        let now = Date.timeIntervalSinceReferenceDate
        let (x, y) = StageBackground.light(i, at: now)
        l.position = CGPoint(x: x * size.width, y: y * size.height)
        // One full period of each motion, sampled finely enough that the cubic keyframes follow the sine smoothly.
        let p = StageBackground.periods[i % StageBackground.periods.count]
        let start = CACurrentMediaTime()
        for (key, period, coordinate) in [("position.x", p, { (t: Double) in StageBackground.light(i, at: t).x * size.width }),
                                          ("position.y", p * 1.3, { (t: Double) in StageBackground.light(i, at: t).y * size.height })] {
            let a = CAKeyframeAnimation(keyPath: key)
            let samples = 120
            // Values over one period starting at a whole multiple of it, so the loop joins; the start of the animation
            // is set back by where the clock is in that period.
            let origin = (now / period).rounded(.down) * period
            a.values = (0...samples).map { coordinate(origin + period * Double($0) / Double(samples)) }
            a.calculationMode = .cubic
            a.duration = period
            a.repeatCount = .infinity
            a.beginTime = start - (now - origin)
            a.isRemovedOnCompletion = false
            l.add(a, forKey: key)
        }
        return l
    }
}
