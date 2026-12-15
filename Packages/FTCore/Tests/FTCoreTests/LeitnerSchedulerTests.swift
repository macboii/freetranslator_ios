import Testing
import Foundation
@testable import FTCore

@Suite struct LeitnerSchedulerTests {
    let scheduler = LeitnerScheduler()
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return c
    }
    var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 21))! }

    private func days(until date: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: date).day!
    }

    @Test func knowingMovesUpAndSpacesOut() {
        var box = 1
        var gaps: [Int] = []
        for _ in 0..<5 {
            let result = scheduler.review(box: box, knewIt: true, now: now, calendar: calendar)
            box = result.box
            gaps.append(days(until: result.nextReview))
        }
        #expect(gaps == [3, 7, 14, 30, 30])
        #expect(box == 5)
    }

    @Test func missingSendsBackToBoxOneTomorrow() {
        let result = scheduler.review(box: 4, knewIt: false, now: now, calendar: calendar)
        #expect(result.box == 1)
        #expect(days(until: result.nextReview) == 1)
    }

    @Test func dueComparesDates() {
        #expect(scheduler.isDue(nextReview: now, now: now))
        #expect(!scheduler.isDue(nextReview: now.addingTimeInterval(60), now: now))
    }

    @Test(arguments: [
        ("station", false), ("subway station", false), ("Where is the station?", true),
        ("駅", false), ("駅はどこですか教えてください", true), ("가까운 지하철역이 어디인가요?", true),
    ])
    func phraseDetection(_ text: String, _ expected: Bool) {
        #expect(LeitnerScheduler.isPhrase(text) == expected)
    }
}
