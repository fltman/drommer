import DrommerSession
import Foundation
import SwiftUI
import Testing
@testable import DrommerStage

/// FLASH-AND-STOP-REVIEW F3: the easter egg, drawn at 60 samples a second through its corruption, surge and the eye,
/// over a grey, a white and a black picture, flashes at most three times a second (general and red), and not at all
/// with Reduce Motion. Its own numbers say two; this keeps them there.
@MainActor
@Suite struct GlitchFlashTests {
    func frames(over base: Color, reduceMotion: Bool, until end: Double = 15) -> (lum: [FlashCounter.Frame], red: [FlashCounter.Frame]) {
        let overlay = GlitchOverlay(startedAt: Date(), reduceMotion: reduceMotion)
        var lum: [FlashCounter.Frame] = [], red: [FlashCounter.Frame] = []
        for i in 0...Int(end * 60) {
            let t = Double(i) / 60
            let view = Canvas { g, size in
                g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
                overlay.draw(Glitch.phase(t), t: t, in: &g, size: size)
            }
            guard let s = StageSampler.sample(view, at: t) else { continue }
            lum.append(s.luminance)
            red.append(s.red)
        }
        return (lum, red)
    }

    @Test(arguments: [0.5, 1.0, 0.0])
    func theGlitchStaysUnderThreeFlashesASecond(grey: Double) {
        let f = frames(over: Color(white: grey), reduceMotion: false)
        #expect(f.lum.count > 800)
        let general = FlashCounter.worstFlashesPerSecond(f.lum), red = FlashCounter.worstRedFlashesPerSecond(f.red)
        #expect(general <= 3, "general flashes over \(grey): \(general) a second")
        #expect(red <= 3, "red flashes over \(grey): \(red) a second")
    }

    @Test func withReduceMotionItDoesntFlash() {
        let f = frames(over: Color(white: 0.5), reduceMotion: true)
        // The phases still change (four times in 13 s) but never back and forth.
        #expect(FlashCounter.worstFlashesPerSecond(f.lum) <= 1)
        #expect(FlashCounter.worstRedFlashesPerSecond(f.red) <= 1)
    }
}
