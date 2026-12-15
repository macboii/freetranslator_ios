import Foundation
import NaturalLanguage
import FTCore

/// Turns every word of a paragraph into a link that opens the dictionary popup instead of a URL.
/// Pure text work with no UI, so it runs on any thread.
enum DocumentWordLinks {
    static let scheme = "zeroword"

    static func linked(_ text: String, language: Language?) -> AttributedString {
        var attributed = AttributedString(text)
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        if let language { tokenizer.setLanguage(NLLanguage(rawValue: language.code)) }
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = String(text[range])
            guard word.unicodeScalars.contains(where: CharacterSet.letters.contains),
                  let encoded = word.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
                  let url = URL(string: "\(scheme)://lookup?w=\(encoded)"),
                  let target = Range(range, in: attributed) else { return true }
            attributed[target].link = url
            return true
        }
        return attributed
    }

    /// The word a link stands for, or `nil` for ordinary URLs.
    static func word(from url: URL) -> String? {
        guard url.scheme == scheme else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "w" }?.value
    }
}
