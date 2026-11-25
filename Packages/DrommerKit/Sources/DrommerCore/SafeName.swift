import Foundation

/// A name from a talk or a slide made safe as a file name (COMFORT, the series' rule): no `/`, `:`, `\`, line breaks
/// or control characters, no leading dot, NFC, at most 120 characters (the extension kept). Empty becomes `fallback`.
public enum SafeName {
    public static let limit = 120

    public static func file(_ name: String, fallback: String) -> String {
        let cleaned = String(String.UnicodeScalarView(name.precomposedStringWithCanonicalMapping.unicodeScalars.filter { s in
            !["/", ":", "\\"].contains(Character(s)) && !CharacterSet.controlCharacters.contains(s) && !CharacterSet.newlines.contains(s)
        }))
        var s = cleaned.trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst(); s = s.trimmingCharacters(in: .whitespaces) }
        guard !s.isEmpty else { return fallback }
        guard s.count > limit else { return s }
        let ext = (s as NSString).pathExtension
        if !ext.isEmpty, ext.count < 10 {
            let stem = String((s as NSString).deletingPathExtension.prefix(limit - ext.count - 1)).trimmingCharacters(in: .whitespaces)
            return stem + "." + ext
        }
        return String(s.prefix(limit)).trimmingCharacters(in: .whitespaces)
    }
}
