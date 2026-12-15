import XCTest

final class VocabularyFlowUITests: XCTestCase {
    private let wait: TimeInterval = 15

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        return app
    }

    private func translate(_ text: String, in app: XCUIApplication) {
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: wait))
        input.tap()
        input.typeText(text)
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: wait))
    }

    // IT-47: save → vocabulary tab → review card → know → summary.
    func testSaveThenReview() {
        let app = launch()
        translate("가까운 지하철역이 어디인가요?", in: app)
        app.buttons["saveVocabulary"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["toast.saved"].firstMatch.waitForExistence(timeout: wait))
        app.tabBars.buttons.element(boundBy: 2).tap()
        let review = app.buttons["vocabulary.review"]
        XCTAssertTrue(review.waitForExistence(timeout: wait))
        review.tap()
        let know = app.buttons["알아요"]
        XCTAssertTrue(know.waitForExistence(timeout: wait))
        know.tap()
        XCTAssertTrue(app.staticTexts["복습을 마쳤어요"].waitForExistence(timeout: wait))
    }

    // IT-48: edit the result by hand, then revert.
    func testEditResultAndRevert() {
        let app = launch()
        translate("안녕하세요", in: app)
        app.buttons["result.more"].tap()
        app.buttons["result.edit"].tap()
        let editor = app.textViews["edit.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: wait))
        editor.tap()
        editor.press(forDuration: 1.2)
        if app.menuItems["전체 선택"].waitForExistence(timeout: 3) { app.menuItems["전체 선택"].tap() }
        editor.typeText("Hi there")
        app.buttons["edit.save"].tap()
        let result = app.staticTexts["result.primary"]
        wait(for: [expectation(for: NSPredicate(format: "label == %@", "Hi there"), evaluatedWith: result)], timeout: wait)
        app.buttons["result.revert"].tap()
        wait(for: [expectation(for: NSPredicate(format: "label BEGINSWITH %@", "[HQ]"), evaluatedWith: result)], timeout: wait)
    }
}
