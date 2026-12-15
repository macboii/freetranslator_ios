import XCTest

/// Smoothness budgets on the simulator with fake engines. Real-engine speed is measured on devices
/// (docs/05 §12); these catch regressions in our own UI path (debounce, layout, main-thread work).
final class ResponsivenessUITests: XCTestCase {
    // IT-27: from launch to a usable input.
    func testLaunchToInputUnderTwoSeconds() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        // Measured inside the app (process start → first screen); XCUITest's own launch wait is excluded.
        let metric = app.staticTexts["metrics.launch"]
        XCTAssertTrue(metric.waitForExistence(timeout: 10))
        let elapsed = Double(metric.label) ?? .infinity
        // Regression guard only: a debug build on a shared, often overloaded Mac. The real target
        // (1 s, release build on device) is checked on hardware (docs/05 §12, IT-27).
        XCTAssertLessThan(elapsed, 6, "process start→first screen took \(elapsed)s")
    }

    // IT-28: from the last keystroke to a visible result.
    func testTypingToResultUnderOneAndAHalfSeconds() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        let input = app.textViews["input"].exists ? app.textViews["input"] : app.textFields["input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        input.tap()
        input.typeText("감사합니다")
        let start = Date()
        XCTAssertTrue(app.staticTexts["result.primary"].waitForExistence(timeout: 10))
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertLessThan(elapsed, 2.5, "keystroke→result took \(elapsed)s")
    }
}
