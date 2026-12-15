import Foundation
import NaturalLanguage
import FTCore

/// On-device language identification for "auto detect".
struct LanguageDetector: Sendable {
    let candidates: [Language]
    var minimumConfidence: Double = 0.5

    func detect(_ text: String) -> Language? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }

        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = candidates.compactMap(Self.nlLanguage(for:))
        recognizer.processString(trimmed)
        guard let (nl, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              confidence >= minimumConfidence else { return nil }
        return Self.language(for: nl, among: candidates)
    }

    private static func nlLanguage(for language: Language) -> NLLanguage? {
        switch language.code {
        case "no": .norwegian
        case "zh-Hans": .simplifiedChinese
        case "zh-Hant": .traditionalChinese
        default: NLLanguage(rawValue: language.code)
        }
    }

    private static func language(for nl: NLLanguage, among candidates: [Language]) -> Language? {
        let code: String = switch nl {
        case .norwegian: "no"
        case .simplifiedChinese: "zh-Hans"
        case .traditionalChinese: "zh-Hant"
        default: nl.rawValue
        }
        return candidates.first { $0.code == code }
    }
}
