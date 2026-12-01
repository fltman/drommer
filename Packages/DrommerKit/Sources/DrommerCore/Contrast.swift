import Foundation

/// WCAG 2.1 contrast, for the theme's table (the-apps THEME.md "Checking a new colour"): relative luminance of sRGB hex
/// colours, a blend of a translucent colour over a surface, and the ratio between two.
public enum Contrast {
    public static func luminance(_ hex: UInt32) -> Double {
        func channel(_ v: UInt32) -> Double {
            let c = Double(v) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(hex >> 16 & 0xff) + 0.7152 * channel(hex >> 8 & 0xff) + 0.0722 * channel(hex & 0xff)
    }

    public static func ratio(_ a: UInt32, _ b: UInt32) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// `top` at `alpha` over `bottom`, as one colour.
    public static func blend(_ top: UInt32, over bottom: UInt32, alpha: Double) -> UInt32 {
        func mix(_ shift: UInt32) -> UInt32 {
            let t = Double(top >> shift & 0xff), b = Double(bottom >> shift & 0xff)
            return UInt32((alpha * t + (1 - alpha) * b).rounded()) << shift
        }
        return mix(16) | mix(8) | mix(0)
    }
}

/// Drömmer's theme as numbers (the series' surfaces from THEME.md, Drömmer's own Nattblå accent), so a test can hold
/// the contrast table and the app's Theme reads the same values.
public enum ThemeColors {
    public static let background: UInt32 = 0x0C0D11
    public static let panel: UInt32 = 0x16171C
    public static let raised: UInt32 = 0x1F2027
    public static let edge: UInt32 = 0x2C2E37
    public static let ink: UInt32 = 0xE8E9EF
    public static let muted: UInt32 = 0x969AA7
    /// Nattblå: text, icons, borders and selection on dark surfaces.
    public static let accent: UInt32 = 0x5B8CFF
    /// For filled surfaces with white text (the default button, your own chat messages).
    public static let accentFill: UInt32 = 0x3D6BE0
    /// A chosen row: Nattblå at this strength over `panel` keeps `muted` text at 4.9 : 1 (28 % gave 4.1).
    public static let chosenRowAlpha = 0.18
    /// A chosen row on the light surfaces (a sheet's list): the fill at this strength over white keeps the secondary
    /// text at 4.5 : 1 or more and black text far above.
    public static let chosenRowAlphaLight = 0.16
    public static let error: UInt32 = 0xFF6B6B
    public static let warning: UInt32 = 0xFFB340
    public static let success: UInt32 = 0x4CD787
    public static let notice: UInt32 = 0x969AA7
    /// The light pair, for settings, sheets and alerts, which follow the system.
    public static let errorLight: UInt32 = 0xC22A26
    public static let warningLight: UInt32 = 0x9A5600
    public static let noticeLight: UInt32 = 0x5F636F
    /// Secondary text on the light surfaces (Settings, sheets, alerts), in place of macOS's own grey (3.4 : 1 measured).
    public static let secondaryLight: UInt32 = 0x5F636F
    public static let successLight: UInt32 = 0x1A733D
}
