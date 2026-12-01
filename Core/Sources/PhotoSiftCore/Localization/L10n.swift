import Foundation

/// Interface language, chosen in Settings. English is the default.
public enum AppLanguage: String, CaseIterable, Sendable {
    case en, pl

    /// The option's name in its own language (shown in Settings).
    public var displayName: String {
        switch self {
        case .en: "English"
        case .pl: "Polski"
        }
    }
}

/// In-code translations: every user-facing string is written as an English / Polish pair, so the language
/// switches at once, without a restart. The app sets `language`; it is written only on the main actor.
public enum L10n {
    nonisolated(unsafe) public static var language: AppLanguage = .en

    public static func tr(_ en: String, _ pl: String, in language: AppLanguage = L10n.language) -> String {
        language == .pl ? pl : en
    }

    /// "1 photo" / "3 photos"; "1 zdjęcie" / "3 zdjęcia" / "5 zdjęć".
    public static func photos(_ count: Int, in language: AppLanguage = L10n.language) -> String {
        language == .pl ? PolishPlural.photos(count) : "\(count) " + (count == 1 ? "photo" : "photos")
    }

    /// "1 RAW file" / "2 RAW files"; "2 pliki RAW".
    public static func rawFiles(_ count: Int, in language: AppLanguage = L10n.language) -> String {
        language == .pl ? PolishPlural.rawFiles(count) : "\(count) RAW " + (count == 1 ? "file" : "files")
    }

    /// The noun form for `count`: English one / other, Polish one / few / many (without the number).
    public static func plural(
        _ count: Int, en one: String, _ other: String, pl plOne: String, _ plFew: String, _ plMany: String,
        in language: AppLanguage = L10n.language
    ) -> String {
        language == .pl
            ? PolishPlural.form(count, one: plOne, few: plFew, many: plMany)
            : (count == 1 ? one : other)
    }

    /// "JPEG, ARW and XMP"; "JPEG, ARW i XMP".
    public static func list(_ items: [String], in language: AppLanguage = L10n.language) -> String {
        guard language == .en else { return PolishPlural.list(items) }
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " and " + items[items.count - 1]
    }
}

/// Shorthand for `L10n.tr`: `tr("Delete", "Usuń")`.
public func tr(_ en: String, _ pl: String) -> String { L10n.tr(en, pl) }
