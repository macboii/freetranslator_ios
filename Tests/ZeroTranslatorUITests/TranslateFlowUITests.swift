import XCTest

/// End-to-end flows on the simulator with fake engines (`-ui-testing`).
/// Real engines are covered by the device checklist (docs/05) and IT list (docs/08).
final class TranslateFlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
    }

    private let wait: TimeInterval = 15

    private func typeInput(_ text: String) {
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: wait))
        input.tap()
        input.typeText(text)
        // Done closes the keyboard and translates at once, so result actions are on screen.
        let done = app.buttons["keyboard.done"]
        if done.waitForExistence(timeout: 2) { done.tap() }
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private var primaryResult: XCUIElement { app.staticTexts["result.primary"] }

    // IT-01
    // IT-98: what the user typed can be copied (button), and selecting text shows the system Copy menu.
    func testInputCanBeCopied() {
        typeInput("Sooner or later")
        let copy = app.buttons["input.copy"]
        XCTAssertTrue(copy.waitForExistence(timeout: wait))
        // With text in the input, Paste steps aside for Copy and Clear.
        XCTAssertFalse(app.buttons["paste"].exists)
        copy.tap()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        input.doubleTap()
        XCTAssertTrue(app.menuItems["복사"].waitForExistence(timeout: 5) || app.buttons["복사"].waitForExistence(timeout: 1))
    }

    func testTypingShowsTranslation() {
        typeInput("안녕하세요")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        XCTAssertTrue(primaryResult.label.contains("안녕하세요"))
        XCTAssertTrue(primaryResult.label.hasPrefix("[HQ]"))
    }

    // IT-02
    func testCompareShowsOtherEnginesAndUseThisPromotes() {
        typeInput("안녕하세요")
        let compare = app.buttons["compare.button"]
        XCTAssertTrue(compare.waitForExistence(timeout: wait))
        compare.tap()
        let mlKit = app.staticTexts["compare.text.mlKit"]
        XCTAssertTrue(mlKit.waitForExistence(timeout: wait))
        XCTAssertTrue(app.staticTexts["compare.text.appleStandard"].exists)

        // The comparison list can sit under the pinned entry bar; scroll it into view like a user would.
        let use = app.buttons["compare.use.mlKit"]
        if !use.isHittable { app.swipeUp() }
        use.tap()
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        XCTAssertTrue(primaryResult.label.hasPrefix("[MLK]"))
    }

    // IT-03
    func testSwapMovesResultIntoInput() {
        typeInput("안녕하세요")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        let translated = primaryResult.label
        app.buttons["swap"].tap()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertEqual(input.value as? String, translated)
    }

    // IT-04
    func testClearEmptiesInputAndShowsRecent() {
        typeInput("안녕하세요")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        app.buttons["clear"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: primaryResult)
        wait(for: [gone], timeout: wait)
        // Paste only shows when the clipboard has text; writing from the runner needs no permission.
        UIPasteboard.general.string = "hello"
        XCTAssertTrue(app.buttons["paste"].waitForExistence(timeout: wait))
        XCTAssertTrue(app.buttons["paste"].label.contains("붙여넣기"))
    }

    // IT-05
    func testLanguageNeedingDownloadShowsDownloadThenTranslates() {
        app.buttons["chip.target"].tap()
        let danish = app.buttons["language.da"]
        XCTAssertTrue(danish.waitForExistence(timeout: wait))
        danish.tap()
        typeInput("안녕하세요")
        let download = app.buttons["download"]
        XCTAssertTrue(download.waitForExistence(timeout: wait))
        download.tap()
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
    }

    // IT-06
    func testCopyShowsConfirmation() {
        typeInput("안녕하세요")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        app.buttons["copy"].tap()
        XCTAssertTrue(element("toast.copied").waitForExistence(timeout: wait))
    }

    // IT-07
    func testHistoryKeepsTranslationAndReopensIt() {
        typeInput("감사합니다")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        app.tabBars.buttons.element(boundBy: 1).tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "감사합니다")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: wait))
        row.tap()
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
    }

    // IT-08
    func testExpandShowsLargeTextAndCloses() {
        typeInput("안녕하세요")
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
        app.buttons["expand"].tap()
        XCTAssertTrue(element("expanded.text").waitForExistence(timeout: wait))
        app.buttons["expanded.close"].tap()
        XCTAssertTrue(primaryResult.waitForExistence(timeout: wait))
    }
}
