import XCTest

/// Device check, on demand (TEST_RUNNER_PROMO_CHECK=1, fresh install): five sentences, then the idle
/// home shows the app recommendation and tapping it opens the App Store card.
final class HomePromoCheckUITests: XCTestCase {
    func testBannerAfterFiveTranslations() throws {
        guard ProcessInfo.processInfo.environment["PROMO_CHECK"] != nil else { throw XCTSkip("on demand") }
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        let skip = app.buttons["건너뛰기"]
        if skip.waitForExistence(timeout: 3) { skip.tap() }
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        for sentence in ["Good morning", "Thank you very much", "How much is this?", "Where is the restroom?", "This is delicious"] {
            if app.buttons["clear"].exists { app.buttons["clear"].tap() }
            input.tap()
            input.typeText(sentence)
            app.buttons["keyboard.done"].tap()
            XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: 20))
        }
        app.terminate()
        app.launch()
        let banner = app.buttons["homePromo.get"]
        let shown = banner.waitForExistence(timeout: 8)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "promo"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(shown, "banner did not appear")
        if shown {
            banner.tap()
            sleep(4)
            let store = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            store.name = "store"
            store.lifetime = .keepAlways
            add(store)
        }
    }
}
