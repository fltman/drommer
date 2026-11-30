import AppKit
import QuartzCore
import Testing
@testable import DrommerStage

@MainActor @Suite struct MovingBackgroundTests {
    /// The moving background is layers the render server moves (no SwiftUI layout for it): one radial light per colour,
    /// each with endless keyframe animations across and down at the background's own periods, starting where the clock
    /// puts the light, so every window shows the same phase.
    @Test func eachLightDriftsOnItsOwnEndlessAnimations() throws {
        let view = MovingBackgroundView(frame: CGRect(x: 0, y: 0, width: 960, height: 540))
        view.set(base: .black, lights: [CGColor(red: 0.1, green: 0.2, blue: 0.5, alpha: 1), CGColor(red: 0.1, green: 0.4, blue: 0.5, alpha: 1),
                                         CGColor(red: 0.2, green: 0.2, blue: 0.6, alpha: 1)], strength: 0.7)
        view.layout()
        let lights = try #require(view.layer?.sublayers?.compactMap { $0 as? CAGradientLayer })
        #expect(lights.count == 3)
        for (i, l) in lights.enumerated() {
            #expect(l.type == .radial)
            let across = try #require(l.animation(forKey: "position.x") as? CAKeyframeAnimation)
            let down = try #require(l.animation(forKey: "position.y") as? CAKeyframeAnimation)
            let p = StageBackground.periods[i]
            #expect(across.duration == p && down.duration == p * 1.3)
            #expect(across.repeatCount == .infinity && down.repeatCount == .infinity)
            // The loop joins: the last value is the first.
            let xs = try #require(across.values as? [Double])
            #expect(abs(xs.first! - xs.last!) < 0.001)
            #expect(abs(l.bounds.width - 2 * 960 * StageBackground.radius(i)) < 0.001)
        }
    }

    @Test func aChangeOfColoursBuildsTheLightsAgain() throws {
        let view = MovingBackgroundView(frame: CGRect(x: 0, y: 0, width: 480, height: 270))
        view.set(base: .black, lights: [CGColor(red: 1, green: 0, blue: 0, alpha: 1)], strength: 0.5)
        view.layout()
        view.set(base: .black, lights: [CGColor(red: 0, green: 1, blue: 0, alpha: 1), CGColor(red: 0, green: 0, blue: 1, alpha: 1)], strength: 0.5)
        view.layout()
        #expect(view.layer?.sublayers?.compactMap { $0 as? CAGradientLayer }.count == 2)
    }
}
