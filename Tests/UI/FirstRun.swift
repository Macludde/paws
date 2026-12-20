import XCTest

final class FirstRun: XCTestCase {
    @MainActor private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testSetupBeforeScreenTime() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Randomize"].waitForExistence(timeout: 10))
        capture("Choose a pet")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Find a dog or cat breed'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Cat"].waitForExistence(timeout: 5))
        capture("Dog or cat")
        app.buttons["Cat"].tap()
        XCTAssertTrue(app.navigationBars["Cat breeds"].waitForExistence(timeout: 5))
        capture("Cat breeds")
        app.buttons["Abyssinian"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
        capture("Cat editor")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Allow Screen Time"].waitForExistence(timeout: 5))
        capture("Screen Time permission")
    }

    @MainActor func testLocalDashboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-today"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
        for tab in ["Today", "Limits", "Activity"] { XCTAssertTrue(app.tabBars.buttons[tab].exists) }
        XCTAssertFalse(app.buttons["Friends"].exists)
        capture("Today")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        capture("Settings")
        app.swipeUp()
        app.buttons["Privacy"].tap()
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 5))
        capture("Privacy")
    }
}
