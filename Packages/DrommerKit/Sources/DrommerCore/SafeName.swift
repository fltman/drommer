import Foundation

/// A name from a talk or a slide made safe as a file name (COMFORT, the series' rule): no `/`, `:`, `\`, line breaks
/// or control characters, no leading dot, NFC, at most 120 characters and 240 bytes in UTF-8, cut before the
/// extension (which is kept), never inside a character. Empty becomes `fallback`.
public enum SafeName {
    public static let limit = 120
    public static let byteLimit = 240

    public static func file(_ name: String, fallback: String) -> String {
        // Control characters (Cc) and line breaks go, and the bidirectional overrides, which can make "gpj.exe" read as
        // "exe.jpg". Other format characters stay: the zero-width joiner holds an emoji family together.
        let bidi: ClosedRange<UInt32> = 0x202A...0x202E, isolates: ClosedRange<UInt32> = 0x2066...0x2069
        let cleaned = String(String.UnicodeScalarView(name.precomposedStringWithCanonicalMapping.unicodeScalars.filter { s in
            !["/", ":", "\\"].contains(Character(s)) && s.properties.generalCategory != .control && !CharacterSet.newlines.contains(s)
                && !bidi.contains(s.value) && !isolates.contains(s.value) && s.value != 0x200E && s.value != 0x200F
        }))
        var s = cleaned.trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst(); s = s.trimmingCharacters(in: .whitespaces) }
        guard !s.isEmpty else { return fallback }
        guard s.count > limit || s.utf8.count > byteLimit else { return s }
        let ext = (s as NSString).pathExtension
        let hasExt = !ext.isEmpty && ext.count < 10
        let stem = hasExt ? (s as NSString).deletingPathExtension : s
        let tail = hasExt ? "." + ext : ""
        // Whole characters (an emoji with its modifiers stays whole) until either limit would be passed.
        var out = ""
        for ch in stem {
            let next = out + String(ch)
            guard next.count + tail.count <= limit, next.utf8.count + tail.utf8.count <= byteLimit else { break }
            out = next
        }
        out = out.trimmingCharacters(in: .whitespaces)
        return out.isEmpty ? fallback : out + tail
    }
}
