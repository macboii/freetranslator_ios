import Foundation

/// One distinct translation and every engine that produced it (F14).
public struct MergedResult: Sendable, Equatable {
    public let text: String
    public let engines: [Engine]

    public init(text: String, engines: [Engine]) {
        self.text = text
        self.engines = engines
    }
}

/// Collapses results that differ only in case, whitespace or trailing punctuation.
public enum ResultMerger {
    public static func merge(_ results: [(engine: Engine, text: String)]) -> [MergedResult] {
        var order: [String] = []
        var texts: [String: String] = [:]
        var engines: [String: [Engine]] = [:]

        for result in results {
            let key = normalize(result.text)
            guard !key.isEmpty else { continue }
            if engines[key] == nil {
                order.append(key)
                texts[key] = result.text
            }
            engines[key, default: []].append(result.engine)
        }
        return order.compactMap { key in
            guard let text = texts[key], let list = engines[key] else { return nil }
            return MergedResult(text: text, engines: list)
        }
    }

    static func normalize(_ text: String) -> String {
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .lowercased()
        let trailing = CharacterSet(charactersIn: ".。!！?？,，、…~ ")
        return collapsed.trimmingCharacters(in: trailing)
    }
}
