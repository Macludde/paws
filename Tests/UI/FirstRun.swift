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
        app.launchArguments = ["-preview-setup"]
        app.launch()
        XCTAssertTrue(app.buttons["Randomize"].waitForExistence(timeout: 10))
        capture("Choose a pet")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Find a dog or cat breed'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Cat"].waitForExistence(timeout: 5))
        capture("Dog or cat")
        let choose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Find a dog or cat breed'")).firstMatch
        for species in ["Dog", "Cat"] {
            app.buttons[species].tap()
            let random = app.buttons["Randomize for me"]
            XCTAssertTrue(random.waitForExistence(timeout: 5))
            capture("Random \(species)")
            random.tap()
            XCTAssertTrue(app.buttons["Undo appearance change"].waitForExistence(timeout: 5))
            app.buttons["Undo appearance change"].tap()
            choose.tap()
        }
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

    @MainActor func testAppRecommendations() {
        let app = XCUIApplication()
        app.launchArguments = ["-preview-pick"]
        app.launch()
        XCTAssertTrue(app.buttons["Choose categories & apps"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Next"].isEnabled)
        XCTAssertTrue(app.staticTexts["Search by app name in Screen Time, or tap the arrow beside a category to see its apps."].exists)
        XCTAssertFalse(app.buttons["Choose apps for suggestion 1"].exists)
        capture("Recommendations")
    }

    @MainActor func testReturningUserSkipsSetupDuringSlowLaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-today", "-slow-launch"]
        app.launch()
        XCTAssertTrue(app.images["Opening Paws"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Randomize"].exists)
        XCTAssertFalse(app.buttons["Allow Screen Time"].exists)
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
    }

    @MainActor func testReturningUserCanReconnectWithoutSetup() {
        let app = XCUIApplication()
        app.launchArguments = ["-preview-reconnect"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Reconnect Screen Time"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Randomize"].exists)
    }

    @MainActor func testLocalDashboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-today"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].waitForExistence(timeout: 10))
        for tab in ["Today", "Limits", "Activity"] { XCTAssertTrue(app.tabBars.buttons[tab].exists) }
        XCTAssertFalse(app.buttons["Friends"].exists)
        XCTAssertTrue(app.buttons["Start focus"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Focus score:'")).firstMatch.exists)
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
