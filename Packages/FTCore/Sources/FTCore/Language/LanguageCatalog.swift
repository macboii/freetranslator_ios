import Foundation

/// Planned engine coverage per language (docs/06-language-matrix.md).
///
/// This is planning data, not ground truth: the app must still ask each framework at runtime.
/// It drives ordering and grouping in the language picker before runtime checks finish.
public struct LanguageCatalog: Sendable {
    public struct Entry: Hashable, Sendable {
        public let language: Language
        public let plannedApple: Bool
        public let plannedMLKit: Bool
        public let plannedFoundationModels: Bool
        public let isRightToLeft: Bool
    }

    public let entries: [Entry]

    public init(entries: [Entry]) {
        self.entries = entries
    }

    public func entry(for language: Language) -> Entry? {
        entries.first { $0.language == language }
    }

    public var languages: [Language] { entries.map(\.language) }

    public static let planned: LanguageCatalog = {
        let apple = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "es", "fr", "de", "it", "pt",
                     "ru", "ar", "hi", "id", "th", "vi", "tr", "pl", "nl", "uk"]
        let mlKitOnly = ["da", "sv", "no", "fi", "is", "cs", "sk", "sl", "hr", "hu",
                         "ro", "bg", "el", "et", "lv", "lt", "be", "mk", "sq", "ka",
                         "mt", "ga", "cy", "ca", "gl", "he", "fa", "ur", "bn", "gu",
                         "mr", "ta", "te", "kn", "ms", "tl", "sw", "af", "ht", "eo"]
        let foundationModels: Set<String> = ["en", "fr", "de", "it", "es", "pt", "da", "nl", "no",
                                             "sv", "tr", "zh-Hans", "zh-Hant", "ja", "ko", "vi"]
        let rtl: Set<String> = ["ar", "he", "fa", "ur"]

        let appleEntries = apple.map {
            Entry(language: Language($0), plannedApple: true, plannedMLKit: true,
                  plannedFoundationModels: foundationModels.contains($0), isRightToLeft: rtl.contains($0))
        }
        let mlKitEntries = mlKitOnly.map {
            Entry(language: Language($0), plannedApple: false, plannedMLKit: true,
                  plannedFoundationModels: foundationModels.contains($0), isRightToLeft: rtl.contains($0))
        }
        return LanguageCatalog(entries: appleEntries + mlKitEntries)
    }()
}
