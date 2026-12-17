import XCTest

#if targetEnvironment(simulator)
final class CardScanUITests: XCTestCase {
    func testCancelInBothModes() {
        let app = XCUIApplication()
        app.launchArguments = ["-scanDemo", "-holdScan"]
        app.launch()
        app.buttons["Scan inline"].tap()
        XCTAssertTrue(app.textFields["Card number"].isHittable)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Scan card"].waitForExistence(timeout: 3))
        app.buttons["Scan card"].tap()
        app.buttons["Cancel and type"].tap()
        XCTAssertTrue(app.buttons["Scan inline"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Scan card"].isEnabled)
        XCTAssertTrue(app.buttons["Clear"].isEnabled)
    }

    func testSimpleCardFullScreen() { expectComplete(dense: false) }
    func testDenseCardInline() { expectComplete(dense: true, inline: true) }
    func testDenseCardFullScreen() { expectComplete(dense: true) }

    func testFixtureWithAllFieldsFills() {
        expectFixture("full", status: "Scan complete. Review the details.", number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutCodeFillsTheRest() {
        expectFixture("no-cvv", status: "Captured number and expiry date. Enter the security code.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutExpiryFillsTheRest() {
        expectFixture("no-expiry", status: "Captured number and security code. Enter the expiry date.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithNumberOnlyFillsTheNumber() {
        expectFixture("number-only", status: "Captured number. Enter the expiry date and security code.",
                      number: "4242 4242 4242 4242")
    }

    func testFixtureWithoutNumberTimesOut() {
        expectFixture("no-number", status: "Scan timed out. Try again with better lighting or type the card.", number: nil)
    }

    private func expectFixture(_ variant: String, status expected: String, number: String?) {
        let app = XCUIApplication()
        app.launchArguments = ["-scanDemo", "-scanFixture", variant]
        app.launch()
        app.buttons["Scan card"].tap()
        waitForStatus(expected, in: app, context: variant)
        if let number = number {
            XCTAssertEqual(app.textFields["Card number"].value as? String, number)
        }
    }

    private func expectComplete(dense: Bool, inline: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = dense ? ["-scanDemo", "-denseScan"] : ["-scanDemo"]
        app.launch()
        app.buttons[inline ? "Scan inline" : "Scan card"].tap()
        waitForStatus("Scan complete. Review the details.", in: app, context: dense ? "dense" : "simple")
        XCTAssertEqual(app.textFields["Card number"].value as? String, dense ? "4000 0000 0000 0002" : "4242 4242 4242 4242")
        XCTAssertEqual(app.textFields["MM/YY"].value as? String, dense ? "08/34" : "12/32")
        XCTAssertEqual(app.textFields["CVC"].value as? String, "123")
    }

    private func waitForStatus(_ expected: String, in app: XCUIApplication, context: String) {
        let status = app.staticTexts["scan-status"]
        let done = NSPredicate(format: "label == %@", expected)
        let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: done, object: status)], timeout: 120)
        if result != .completed {
            XCTFail("Expected '\(expected)' for \(context). Status was \(status.exists ? status.label : "no status shown")")
        }
    }
}
#endif
