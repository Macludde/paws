import XCTest

/// Raw screens for the App Store artwork, using a sample week. Run on a 6.9-inch simulator by scripts/simulator.sh.
final class StoreShots: XCTestCase {
    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    @MainActor private func capture(_ name: String) {
        // Let sheets, tab changes and the pet's entrance settle.
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "store-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor func testDashboard() {
        let app = open("-preview-store", "-focusing")
        XCTAssertTrue(app.buttons["End early"].waitForExistence(timeout: 10))
        capture("today")
        app.tabBars.buttons["Activity"].tap()
        XCTAssertTrue(app.staticTexts["Last 7 days"].waitForExistence(timeout: 5))
        capture("activity")
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.swipeUp()
        app.buttons["Privacy"].tap()
        XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 5))
        capture("privacy")
    }

    @MainActor func testLimits() {
        let app = open("-preview-store", "-many-limits")
        XCTAssertTrue(app.tabBars.buttons["Limits"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Limits"].tap()
        XCTAssertTrue(app.staticTexts["Sports"].waitForExistence(timeout: 5))
        capture("limits")
    }

    @MainActor func testAsleep() {
        let app = open("-preview-store", "-asleep")
        XCTAssertTrue(app.staticTexts["Mochi is fast asleep."].waitForExistence(timeout: 10))
        capture("asleep")
    }

    @MainActor func testPets() {
        let app = open("-preview-setup")
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 10))
        app.buttons["Get started"].tap()
        XCTAssertTrue(app.buttons["Meet your pet"].waitForExistence(timeout: 5))
        app.buttons["Meet your pet"].tap()
        XCTAssertTrue(app.buttons["Randomize"].waitForExistence(timeout: 10))
        let choose = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Find a dog or cat breed'")).firstMatch
        choose.tap()
        app.buttons["Dog"].tap()
        XCTAssertTrue(app.navigationBars["Dog breeds"].waitForExistence(timeout: 5))
        capture("breeds")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Cat"].tap()
        XCTAssertTrue(app.buttons["Bengal"].waitForExistence(timeout: 5))
        app.buttons["Bengal"].tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
        capture("editor")
    }
}
