import XCTest

/// Captures the busiest screens in long languages (de, fr) and a fallback locale (ar → English)
/// for layout review. Run on demand: screenshots land in /tmp/ft_l10n_<lang>_<screen>.png.
final class LocalizationScreenshotUITests: XCTestCase {
    private func shoot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_l10n_\(name).png"))
    }

    private func run(language: String, locale: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: 15))
        input.tap()
        input.typeText("가까운 지하철역이 어디인가요?")
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.buttons["compare.button"].waitForExistence(timeout: 15))
        app.buttons["compare.button"].tap()
        _ = app.staticTexts["compare.text.mlKit"].waitForExistence(timeout: 15)
        shoot("\(language)_home")
        app.tabBars.buttons.element(boundBy: 3).tap()
        sleep(1)
        shoot("\(language)_settings")
    }

    func testGerman() { run(language: "de", locale: "de_DE") }
    func testFrench() { run(language: "fr", locale: "fr_FR") }
    /// Arabic is not a UI language: the app must fall back to English.
    func testUnsupportedFallsBackToEnglish() {
        run(language: "ar", locale: "ar_SA")
        let app = XCUIApplication()
        XCTAssertTrue(app.tabBars.buttons["Settings"].exists || app.navigationBars["Settings"].exists,
                      "expected English UI for an unsupported device language")
    }
}

/// Largest accessibility text size: the busiest screen must not clip or overlap (IT-21).
final class LargeTextScreenshotUITests: XCTestCase {
    func testLargestTextSize() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: 15))
        input.tap()
        input.typeText("가까운 지하철역이 어디인가요?")
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: 15))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_xxxl_home.png"))
    }
}
