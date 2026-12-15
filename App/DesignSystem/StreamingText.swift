import Foundation

/// Typing effect for live speech (recording captions and voice input): recognizers send words in
/// groups, so text is revealed a character at a time to stream instead of jumping. Pure steps, testable.
nonisolated enum LiveCaptionTyping {
    static let tickMilliseconds = 22

    static func commonPrefix(_ a: String, _ b: String) -> String {
        String(zip(a, b).prefix { $0 == $1 }.map(\.0))
    }

    /// One character per tick normally (~45/s, faster than speech); a long backlog shrinks in a few ticks.
    static func next(shown: String, target: String) -> String {
        let remaining = target.count - shown.count
        guard remaining > 0 else { return target }
        let step = max(1, remaining / 8)
        return String(target.prefix(shown.count + step))
    }
}
