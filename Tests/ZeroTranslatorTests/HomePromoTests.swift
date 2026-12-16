import Foundation
import Testing
@testable import ZeroTranslator

@MainActor
struct HomePromoTests {
    private func defaults() -> UserDefaults {
        let name = "home-promo-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func waitsForFiveTranslations() {
        let store = defaults()
        for _ in 0..<4 { HomePromo.recordTranslation(store) }
        #expect(!HomePromo.isDue(store))
        HomePromo.recordTranslation(store)
        #expect(HomePromo.isDue(store))
    }

    @Test func showsAtMostOnceAWeek() {
        let store = defaults()
        for _ in 0..<5 { HomePromo.recordTranslation(store) }
        let now = Date()
        HomePromo.markShown(store, now: now)
        #expect(!HomePromo.isDue(store, now: now.addingTimeInterval(6 * 24 * 3600)))
        #expect(HomePromo.isDue(store, now: now.addingTimeInterval(7 * 24 * 3600)))
    }

    @Test func closingHidesItForThirtyDays() {
        let store = defaults()
        for _ in 0..<5 { HomePromo.recordTranslation(store) }
        let now = Date()
        HomePromo.close(store, now: now)
        #expect(!HomePromo.isDue(store, now: now.addingTimeInterval(29 * 24 * 3600)))
        #expect(HomePromo.isDue(store, now: now.addingTimeInterval(30 * 24 * 3600)))
    }
}
