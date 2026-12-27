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
        XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        capture("Welcome")
        app.buttons["Get started"].tap()
        let more = app.buttons["Try it: 10 more minutes"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        XCTAssertTrue(more.isHittable)
        let last = app.staticTexts["Limits and energy reset overnight, at 03:00."]
        XCTAssertLessThan(last.frame.maxY, app.buttons["Meet your pet"].frame.minY, "Explainer needs scrolling")
        Thread.sleep(forTimeInterval: 1)
        capture("How it works")
        for energy in [70, 40, 10] {
            more.tap()
            XCTAssertTrue(app.staticTexts["\(energy) energy"].waitForExistence(timeout: 5))
        }
        XCTAssertTrue(app.staticTexts["Your pet is fast asleep."].exists)
        Thread.sleep(forTimeInterval: 1)
        capture("How it works asleep")
        app.buttons["Sleep until morning"].tap()
        XCTAssertTrue(app.staticTexts["100 energy"].waitForExistence(timeout: 5))
        app.buttons["Meet your pet"].tap()
        XCTAssertTrue(app.buttons["Randomize"].waitForExistence(timeout: 10))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Meet your pet"].waitForExistence(timeout: 5))
        app.buttons["Meet your pet"].tap()
        XCTAssertTrue(app.buttons["Randomize"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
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
        XCTAssertFalse(app.buttons["Get started"].exists)
        XCTAssertFalse(app.buttons["Randomize"].exists)
        XCTAssertFalse(app.buttons["Allow Screen Time"].exists)
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
    }

    /// The keyboard resizes Today behind the sheet, which must not close it.
    @MainActor func testQuietPassStaysOpenWithKeyboard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-store", "-quiet-pass"]
        app.launch()
        let open = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quiet Pass'")).firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        let title = app.navigationBars["Quiet Pass"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<12 {
            XCTAssertTrue(title.exists, "Quiet Pass closed by itself")
            Thread.sleep(forTimeInterval: 0.25)
        }
        capture("Quiet Pass")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(title.exists)
    }

    @MainActor func testLatePermissionDoesNotAskToReconnect() {
        let app = XCUIApplication()
        app.launchArguments = ["-preview-today", "-late-permission"]
        app.launch()
        XCTAssertFalse(app.staticTexts["Reconnect Screen Time"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Reconnect Screen Time"].exists)
    }

    @MainActor func testReturningUserCanReconnectWithoutSetup() {
        let app = XCUIApplication()
        app.launchArguments = ["-preview-reconnect"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Reconnect Screen Time"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Get started"].exists)
        XCTAssertFalse(app.buttons["Randomize"].exists)
    }

    @MainActor func testAnalyticsQuestionIsAskedOnce() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-preview-store", "-ask-analytics"]
        app.launch()
        XCTAssertTrue(app.buttons["No thanks"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Yes, share"].isHittable)
        capture("Analytics question")
        app.buttons["No thanks"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["No thanks"].exists)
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
        XCTAssertEqual(app.switches["Share usage analytics"].firstMatch.value as? String, "0")
        capture("Privacy")
    }
}
