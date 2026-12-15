import Foundation

/// A piece of text the camera currently sees. `top` is 0 (top of frame) … 1 (bottom).
public struct RecognizedText: Sendable, Equatable {
    public let text: String
    public let top: Double

    public init(text: String, top: Double) {
        self.text = text
        self.top = top
    }
}

/// Turns jittery per-frame OCR into a calm list (F5): a line appears only after it has been seen
/// continuously for `requiredDuration`, duplicates collapse, and order follows the page top to bottom.
public struct TextStabilizer: Sendable {
    public var requiredDuration: TimeInterval
    public var maxItems: Int
    private var firstSeen: [String: Date] = [:]

    public init(requiredDuration: TimeInterval = 0.5, maxItems: Int = 12) {
        self.requiredDuration = requiredDuration
        self.maxItems = maxItems
    }

    /// Returns stable lines as (key, display text), sorted top to bottom.
    public mutating func update(_ items: [RecognizedText], now: Date) -> [(key: String, text: String)] {
        var seenNow: [String: RecognizedText] = [:]
        for item in items {
            let key = Self.key(item.text)
            guard Self.isMeaningful(key) else { continue }
            if let existing = seenNow[key], existing.top <= item.top { continue }
            seenNow[key] = item
        }
        firstSeen = firstSeen.filter { seenNow[$0.key] != nil }
        for key in seenNow.keys where firstSeen[key] == nil {
            firstSeen[key] = now
        }
        return seenNow
            .filter { key, _ in now.timeIntervalSince(firstSeen[key] ?? now) >= requiredDuration }
            .sorted { $0.value.top < $1.value.top }
            .prefix(maxItems)
            .map { (key: $0.key, text: Self.clean($0.value.text)) }
    }

    public mutating func reset() {
        firstSeen.removeAll()
    }

    static func clean(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func key(_ text: String) -> String {
        clean(text).lowercased()
    }

    /// Single characters and pure punctuation are OCR noise, not something to translate.
    static func isMeaningful(_ key: String) -> Bool {
        let letters = key.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        return letters.count >= 2 || (letters.count == 1 && key.unicodeScalars.contains { $0.value > 0x2E80 })
    }
}
