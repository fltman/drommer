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
}
