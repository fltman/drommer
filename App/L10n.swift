import Foundation

/// Every word the window shows comes from `Localizable.xcstrings`, in English and Swedish (SIBLINGS "Språk").
/// Keys are names; `scripts/check-strings.py` checks that each one used here exists in both languages.
enum L10n {
    static func t(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: nil, table: "Localizable")
    }

    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale.current, arguments: args)
    }

    /// A count with its plural form in the user's language ("1 slide", "2 slides"; COMFORT 20): the key has the
    /// forms one and other in the catalog (key#one and key#other in scripts/strings.tsv), as in Jämmer.
    static func count(_ key: String, _ n: Int) -> String {
        String.localizedStringWithFormat(t(key), n)
    }
}
