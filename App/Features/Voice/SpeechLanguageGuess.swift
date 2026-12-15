import Foundation
import NaturalLanguage
import FTCore

/// Notices when a recognizer is listening in the wrong language, from what it wrote: a Korean
/// recognizer hearing English writes Latin letters ("Hows the wister"), and the reverse writes
/// Hangul. One sentence mixing languages is out of scope for 1.0.
enum SpeechLanguageGuess {
    enum Script: Equatable { case latin, hangul, kana, han, thai, cyrillic, arabic, devanagari, other }

    static func script(of language: Language) -> Script {
        switch language.code {
        case "ko": .hangul
        case "ja": .kana
        case "zh-Hans", "zh-Hant": .han
        case "th": .thai
        case "ru", "uk": .cyrillic
        case "ar": .arabic
        case "hi": .devanagari
        default: .latin
        }
    }

    /// The most common script among the letters of `text`, however short.
    static func script(ofText text: String) -> Script? {
        var counts: [Script: Int] = [:]
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            counts[script(ofScalar: scalar), default: 0] += 1
        }
        return counts.max(by: { $0.value < $1.value })?.key
    }

    /// The main script of the letters in `text`, if one clearly dominates (70%).
    static func dominantScript(_ text: String) -> Script? {
        var counts: [Script: Int] = [:]
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            counts[script(ofScalar: scalar), default: 0] += 1
        }
        let total = counts.values.reduce(0, +)
        guard total >= 6, let (top, count) = counts.max(by: { $0.value < $1.value }),
              Double(count) / Double(total) >= 0.7 else { return nil }
        return top
    }

    static func script(ofScalar scalar: Unicode.Scalar) -> Script {
        switch scalar.value {
        case 0x41...0x24F: .latin
        case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F: .hangul
        case 0x3040...0x30FF: .kana
        case 0x4E00...0x9FFF: .han
        case 0x0E00...0x0E7F: .thai
        case 0x0400...0x04FF: .cyrillic
        case 0x0600...0x06FF: .arabic
        case 0x0900...0x097F: .devanagari
        default: .other
        }
    }

    /// The language the speaker seems to be using, when it is not `listening`, among `candidates`.
    static func better(than listening: Language, transcript: String, candidates: [Language]) -> Language? {
        guard let written = dominantScript(transcript) else { return nil }
        let others = candidates.filter { $0 != listening }
        if written != script(of: listening) {
            // Wrong script: the speaker uses a language written that way. Japanese recognizers write kanji too.
            let matching = others.filter { script(of: $0) == written || (written == .han && script(of: $0) == .kana) }
            guard !matching.isEmpty else { return nil }
            if matching.count == 1 { return matching[0] }
            return detect(transcript, among: matching) ?? matching.first
        }
        // Same script (e.g. English heard by a Spanish recognizer): only a confident detection.
        let sameScript = others.filter { script(of: $0) == written }
        guard !sameScript.isEmpty, transcript.split(separator: " ").count >= 6,
              let found = detect(transcript, among: sameScript + [listening], minimum: 0.85),
              found != listening else { return nil }
        return found
    }

    private static func detect(_ text: String, among languages: [Language], minimum: Double = 0) -> Language? {
        LanguageDetector(candidates: languages, minimumConfidence: minimum).detect(text)
    }
}
