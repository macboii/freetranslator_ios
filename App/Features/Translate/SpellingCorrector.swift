import UIKit
import FTCore

/// On-device spelling correction with the system dictionary (UITextChecker): no network, no data
/// leaves the phone. Used so a misspelled word ("Astonaut") is not looked up, translated or saved
/// as typed (user report 2026-12-15).
@MainActor
enum SpellingCorrector {
    /// `text` with each misspelled word replaced by the dictionary's first guess, or nil when the
    /// text looks right or the language has no system dictionary.
    static func corrected(_ text: String, language: Language) -> String? {
        guard let code = dictionaryLanguage(for: language) else { return nil }
        let checker = UITextChecker()
        let nsText = text as NSString
        var result = text as NSString
        var offset = 0
        var changed = false
        var position = 0
        while position < nsText.length {
            let wrong = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: nsText.length),
                                                      startingAt: position, wrap: false, language: code)
            guard wrong.location != NSNotFound else { break }
            let word = nsText.substring(with: wrong)
            if let guess = checker.guesses(forWordRange: wrong, in: text, language: code)?.first,
               guess.caseInsensitiveCompare(word) != .orderedSame {
                let fixed = word.first?.isUppercase == true ? guess.prefix(1).uppercased() + guess.dropFirst() : guess
                let target = NSRange(location: wrong.location + offset, length: wrong.length)
                result = result.replacingCharacters(in: target, with: fixed) as NSString
                offset += (fixed as NSString).length - wrong.length
                changed = true
            }
            position = wrong.location + wrong.length
        }
        return changed ? result as String : nil
    }

    private static func dictionaryLanguage(for language: Language) -> String? {
        UITextChecker.availableLanguages.first { $0 == language.code || $0.hasPrefix(language.code + "_") }
    }
}
