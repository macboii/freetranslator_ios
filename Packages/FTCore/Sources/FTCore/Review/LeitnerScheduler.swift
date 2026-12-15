import Foundation

/// Spaced repetition with five boxes (F7): knowing a card moves it up and spaces it out,
/// missing it sends it back to box 1 for tomorrow.
public struct LeitnerScheduler: Sendable {
    /// Days until the next review for boxes 1…5.
    public let intervals: [Int]

    public init(intervals: [Int] = [1, 3, 7, 14, 30]) {
        self.intervals = intervals
    }

    public var maxBox: Int { intervals.count }

    public struct Result: Sendable, Equatable {
        public let box: Int
        public let nextReview: Date
    }

    public func review(box: Int, knewIt: Bool, now: Date, calendar: Calendar = .current) -> Result {
        let newBox = knewIt ? min(max(box, 1) + 1, maxBox) : 1
        let days = intervals[newBox - 1]
        let start = calendar.startOfDay(for: now)
        let next = calendar.date(byAdding: .day, value: days, to: start) ?? now
        return Result(box: newBox, nextReview: next)
    }

    /// New cards are due immediately so they show up in the first review.
    public func isDue(nextReview: Date, now: Date) -> Bool {
        nextReview <= now
    }

    /// Short entries are words, longer ones are phrases (F7 "단어" vs "표현").
    public static func isPhrase(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split(whereSeparator: \.isWhitespace)
        if words.count >= 3 { return true }
        // Scripts without spaces (Japanese, Chinese, Thai): judge by length instead.
        return words.count <= 1 && trimmed.count > 8 && !trimmed.unicodeScalars.allSatisfy { $0.isASCII }
    }
}
