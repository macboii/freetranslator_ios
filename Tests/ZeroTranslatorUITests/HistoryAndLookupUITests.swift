import XCTest

final class HistoryAndLookupUITests: XCTestCase {
    private let wait: TimeInterval = 15

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        return app
    }

    // IT-68: with no favorites, the favorites filter shows an empty message but the filter
    // and search stay, so "All" brings the list back.
    func testEmptyFavoritesKeepsFilterAndSearch() {
        let app = launch()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: wait))
        input.tap()
        input.typeText("감사합니다")
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: wait))
        app.tabBars.buttons.element(boundBy: 1).tap()
        let favorites = app.buttons["즐겨찾기"]
        XCTAssertTrue(favorites.waitForExistence(timeout: wait))
        favorites.tap()
        XCTAssertTrue(app.staticTexts["즐겨찾기한 번역이 없어요"].waitForExistence(timeout: wait))
        let all = app.buttons["전체"]
        XCTAssertTrue(all.exists, "filter must stay visible when nothing matches")
        all.tap()
        let row = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "감사합니다")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: wait))
    }

    // IT-69: vocabulary → look up a word → meaning → save.
    func testLookUpAndSaveWord() {
        let app = launch()
        app.tabBars.buttons.element(boundBy: 2).tap()
        // The lookup field sits on the vocabulary screen itself (no sheet).
        let field = app.textFields["lookup.input"]
        XCTAssertTrue(field.waitForExistence(timeout: wait))
        field.tap()
        field.typeText("station\n")
        let candidate = app.buttons["lookup.candidate"].firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: wait))
        // Pick the second engine's meaning, then edit it by hand before saving (IT-80, IT-81).
        let candidates = app.buttons.matching(identifier: "lookup.candidate")
        if candidates.count > 1 { candidates.element(boundBy: 1).tap() }
        let meaning = app.textFields["lookup.meaning"].exists ? app.textFields["lookup.meaning"] : app.textViews["lookup.meaning"]
        XCTAssertTrue(meaning.waitForExistence(timeout: wait))
        meaning.tap()
        meaning.typeText(" (역)")
        app.buttons["lookup.save"].tap()
        XCTAssertTrue(app.buttons["단어장에 저장했어요"].waitForExistence(timeout: wait))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_lookup.png"))
    }

    // IT-70: the recording screen opens from the home screen with a start button.
    func testRecordingsScreenOpens() {
        let app = launch()
        app.buttons["entry.recording"].tap()
        XCTAssertTrue(app.buttons["recording.start"].waitForExistence(timeout: wait))
    }

    /// Captures all four tab roots so their top spacing can be compared (IT-82).
    func testTabTopsLineUp() {
        let app = launch()
        for (index, name) in ["translate", "history", "vocabulary", "settings"].enumerated() {
            app.tabBars.buttons.element(boundBy: index).tap()
            sleep(1)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_tab_\(name).png"))
        }
    }
}
