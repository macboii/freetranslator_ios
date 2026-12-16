import XCTest

/// Raw App Store screenshots in every UI language, from the demo content with the real engines
/// (`-demo`). Run on demand on a simulator with network (first run downloads translation models):
///   TEST_RUNNER_SHOT_LANGS="ko en ja" xcodebuild test ... -only-testing:ZeroTranslatorUITests/AppStoreScreenshotUITests
/// Screens land in /tmp/zt_shots/<lang>/<n>_<name>.png (simulator) and as attachments named <lang>_<n>_<name>
/// in the .xcresult (device); scripts/store/screenshots.py frames them.
final class AppStoreScreenshotUITests: XCTestCase {
    static let allLanguages = ["ko", "en", "ja", "zh-Hans", "zh-Hant", "pt-BR", "es", "de", "fr", "vi", "th", "id"]
    private static let locales = ["ko": "ko_KR", "en": "en_US", "ja": "ja_JP", "zh-Hans": "zh_CN", "zh-Hant": "zh_TW",
                                  "pt-BR": "pt_BR", "es": "es_ES", "de": "de_DE", "fr": "fr_FR", "vi": "vi_VN",
                                  "th": "th_TH", "id": "id_ID"]

    override func setUp() {
        continueAfterFailure = true
    }

    func testScreenshots() throws {
        // On demand only: it needs a device with network and takes about 20 minutes.
        guard let requested = ProcessInfo.processInfo.environment["SHOT_LANGS"]?.split(separator: " ").map(String.init) else {
            throw XCTSkip("Set TEST_RUNNER_SHOT_LANGS to shoot App Store screenshots")
        }
        for language in requested.contains("all") ? Self.allLanguages : requested {
            shoot(language)
        }
    }

    private func shoot(_ language: String) {
        let folder = URL(fileURLWithPath: "/tmp/zt_shots/\(language)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func save(_ name: String) {
            sleep(1)
            let shot = XCUIScreen.main.screenshot()
            try? shot.pngRepresentation.write(to: folder.appending(path: "\(name).png"))
            // On a device the file stays on the phone; the attachment comes back in the .xcresult.
            let attachment = XCTAttachment(screenshot: shot)
            attachment.name = "\(language)_\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }

        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-demo-lang", language, "-AppleLanguages", "(\(language))",
                               "-AppleLocale", Self.locales[language] ?? "en_US"]
        app.launch()

        // 1. Home: a question translated (seeding downloads models on the first run).
        guard app.staticTexts["result.primary"].waitForExistence(timeout: 200) else {
            save("0_stuck")
            XCTFail("\(language): no result")
            return
        }
        save("1_home")

        // 2. A recorded lecture with each sentence translated.
        app.buttons["entry.recording"].tap()
        XCTAssertTrue(app.buttons["recording.start"].waitForExistence(timeout: 10))
        // The saved recording is the last row.
        app.cells.element(boundBy: app.cells.count - 1).tap()
        sleep(4)
        save("2_recording")

        // 3. Tapping a word in the recording opens the dictionary.
        let wanted = language == "en" ? "デザイン" : "design"
        let word = app.links.matching(NSPredicate(format: "label == %@", wanted)).firstMatch
        if word.waitForExistence(timeout: 5) {
            word.tap()
            sleep(3)
            save("3_word")
        }
        app.terminate()

        // 4. A menu photo translated (the demo opens it instead of the live camera).
        app.launch()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: 120))
        app.buttons["entry.camera"].tap()
        sleep(8)
        save("4_camera")
        app.terminate()

        // 5–6. Vocabulary and history (relaunch: the seed is in memory, so it is made again).
        app.launch()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: 120))
        app.tabBars.buttons.element(boundBy: 2).tap()
        // Saved words are under "Words", the second segment.
        let words = app.segmentedControls.buttons.element(boundBy: 1)
        if words.waitForExistence(timeout: 5) { words.tap() }
        save("5_vocabulary")
        app.tabBars.buttons.element(boundBy: 1).tap()
        save("6_history")
        app.terminate()
    }
}
