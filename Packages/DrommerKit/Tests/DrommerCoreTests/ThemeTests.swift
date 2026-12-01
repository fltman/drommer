import DrommerCore
import Testing

/// Drömmer's row in the-apps THEME.md: every text colour passes 4.5 : 1 where it is used, borders that matter 3 : 1.
struct ThemeTests {
    typealias T = ThemeColors
    let surfaces = [T.background, T.panel, T.raised]

    @Test func textPassesOnEverySurface() {
        for s in surfaces {
            #expect(Contrast.ratio(T.ink, s) >= 13, "ink")
            #expect(Contrast.ratio(T.muted, s) >= 4.5, "muted")
            #expect(Contrast.ratio(T.accent, s) >= 4.5, "Nattblå as text on \(String(s, radix: 16))")
            for status in [T.error, T.warning, T.success] { #expect(Contrast.ratio(status, s) >= 4.5) }
        }
    }

    @Test func whiteGoesOnTheFillNeverOnTheAccent() {
        #expect(Contrast.ratio(0xFFFFFF, T.accentFill) >= 4.5)
        #expect(Contrast.ratio(0xFFFFFF, T.accent) < 4.5, "white on Nattblå fails: that is why accentFill exists")
    }

    @Test func chipsAndHoverStayReadable() {
        let on = Contrast.blend(T.accent, over: T.panel, alpha: 0.35)
        #expect(Contrast.ratio(T.ink, on) >= 4.5)
        #expect(Contrast.ratio(T.accent, on) >= 3, "the on chip's border")
        let hover = Contrast.blend(0xFFFFFF, over: T.panel, alpha: 0.08)
        #expect(Contrast.ratio(T.ink, hover) >= 4.5 && Contrast.ratio(T.muted, hover) >= 4.5)
        let chosen = Contrast.blend(T.accent, over: T.panel, alpha: T.chosenRowAlpha)
        #expect(Contrast.ratio(T.muted, chosen) >= 4.5 && Contrast.ratio(T.ink, chosen) >= 4.5, "a chosen row's two lines")
        let field = Contrast.blend(T.muted, over: T.panel, alpha: 0.6)
        #expect(Contrast.ratio(field, T.panel) >= 3, "a field's outline")
    }

    @Test func theStatusColoursLightPairPassesOnLightSurfaces() {
        for c in [T.errorLight, T.warningLight, T.noticeLight, T.successLight] {
            #expect(Contrast.ratio(c, 0xFFFFFF) >= 4.5 && Contrast.ratio(c, 0xECECEC) >= 4.5)
        }
    }

    /// A chosen row in a light list (2026-12-01: Drömmer draws its own, the system's would be the user's accent).
    @Test func aChosenRowOnALightSurfaceKeepsItsTextReadable() {
        let chosen = Contrast.blend(T.accentFill, over: 0xFFFFFF, alpha: T.chosenRowAlphaLight)
        #expect(Contrast.ratio(T.secondaryLight, chosen) >= 4.5 && Contrast.ratio(0x000000, chosen) >= 4.5)
    }

    /// Secondary text on the light surfaces (2026-12-01): macOS's own grey, as the contrast pass measured it on the
    /// sheets' white, falls short; Drömmer's own passes on white, Settings' #F8F8F8 and the window grey #ECECEC.
    @Test func secondaryTextPassesOnLightSurfacesWhereTheSystemsGreyDidNot() {
        #expect(Contrast.ratio(0x878787, 0xFEFEFE) < 4.5)
        for surface: UInt32 in [0xFFFFFF, 0xF8F8F8, 0xECECEC] { #expect(Contrast.ratio(T.secondaryLight, surface) >= 4.5) }
    }
}
