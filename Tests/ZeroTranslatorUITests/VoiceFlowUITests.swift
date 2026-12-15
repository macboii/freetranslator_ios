import XCTest

/// Voice and conversation with the scripted recognizer (`-ui-testing`).
final class VoiceFlowUITests: XCTestCase {
    private var app: XCUIApplication!
    private let wait: TimeInterval = 15

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
    }

    // IT-25
    func testVoiceInputAsksLanguageThenTranslates() {
        app.buttons["entry.voice"].tap()
        let korean = app.buttons["language.ko"]
        XCTAssertTrue(korean.waitForExistence(timeout: wait))
        korean.tap()
        let result = app.staticTexts["result.primary"]
        XCTAssertTrue(result.waitForExistence(timeout: wait))
        let translated = NSPredicate(format: "label CONTAINS %@", "역이 어디에 있나요")
        wait(for: [expectation(for: translated, evaluatedWith: result)], timeout: wait)
    }

    // IT-26
    func testConversationBothSidesTranslate() {
        app.buttons["entry.conversation"].tap()
        let myMic = app.buttons["conversation.mic.me"]
        XCTAssertTrue(myMic.waitForExistence(timeout: wait))
        myMic.tap()
        let partnerText = app.staticTexts["conversation.text.partner"]
        XCTAssertTrue(partnerText.waitForExistence(timeout: wait))

        app.buttons["conversation.mic.partner"].tap()
        let myText = app.staticTexts["conversation.text.me"]
        let heard = NSPredicate(format: "label CONTAINS %@", "five minutes")
        wait(for: [expectation(for: heard, evaluatedWith: myText)], timeout: wait)

        app.buttons["conversation.close"].tap()
        XCTAssertTrue(app.buttons["저장"].waitForExistence(timeout: wait))
        app.buttons["저장"].tap()
        XCTAssertTrue(app.buttons["entry.voice"].waitForExistence(timeout: wait))
    }
}

final class CameraFlowUITests: XCTestCase {
    // IT-46: the camera opens from the home screen, explains itself where live text is unavailable
    // (simulator), offers photo translation, and closes.
    func testCameraOpensWithPhotoOptionAndCloses() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        app.buttons["entry.camera"].tap()
        XCTAssertTrue(app.buttons["camera.photo"].waitForExistence(timeout: 15))
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_camera.png"))
        app.buttons["camera.close"].tap()
        XCTAssertTrue(app.buttons["entry.camera"].waitForExistence(timeout: 15))
    }

    // IT-97: first launch with tips showing — the voice button still opens the language sheet on the first tap.
    func testVoiceButtonWorksWhileTipIsShowing() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-ui-testing-tips", "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        sleep(2)  // let the tip popover appear, as it does for a new user
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ft_voicetip.png"))
        app.buttons["entry.voice"].tap()
        XCTAssertTrue(app.buttons["language.ko"].waitForExistence(timeout: 15))
    }
}
