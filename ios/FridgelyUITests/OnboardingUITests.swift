import XCTest

final class OnboardingUITests: XCTestCase {
    @MainActor
    private func snapshot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] {
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
        }
    }

    @MainActor
    func testOnboardingCreatesProfileAndShowsDashboard() {
        let app = XCUIApplication()
        let primary = app.buttons["primaryButton"]
        app.launchArguments = ["-uiTesting"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to Fridgely"].waitForExistence(timeout: 10))
        snapshot("welcome")
        let skater = app.buttons["Make the skater flip"]
        if skater.exists {
            skater.tap()
            snapshot("flip")
        }
        primary.tap()
        XCTAssertTrue(app.staticTexts["Snap your fridge"].waitForExistence(timeout: 5))
        primary.tap()
        XCTAssertTrue(app.staticTexts["Waste less food"].waitForExistence(timeout: 5))
        primary.tap()

        XCTAssertTrue(app.staticTexts["What's your name?"].waitForExistence(timeout: 5))
        XCTAssertFalse(primary.isEnabled)
        let nameField = app.textFields["Your name"]
        nameField.tap()
        nameField.typeText("Rahul Sharma")
        snapshot("name")
        nameField.typeText("\n")

        XCTAssertTrue(app.staticTexts["How old are you?"].waitForExistence(timeout: 5))
        app.pickerWheels.firstMatch.adjust(toPickerWheelValue: "31")
        snapshot("age")
        primary.tap()

        XCTAssertTrue(app.staticTexts["What's your gender?"].waitForExistence(timeout: 5))
        XCTAssertFalse(primary.isEnabled)
        app.buttons["Male"].tap()
        snapshot("gender")
        primary.tap()

        XCTAssertTrue(app.staticTexts["Pick your check-in time"].waitForExistence(timeout: 5))
        primary.tap()
        XCTAssertTrue(app.staticTexts["Answer in one tap"].waitForExistence(timeout: 5))
        app.buttons["Not now"].tap()

        XCTAssertTrue(app.staticTexts["You're all set, Rahul Sharma!"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "31")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Male")).firstMatch.exists)
        snapshot("done")
        primary.tap()

        XCTAssertTrue(app.staticTexts["Hi, Rahul"].waitForExistence(timeout: 5))
        snapshot("dashboard-empty")

        app.buttons["Add item"].tap()
        let itemField = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(itemField.waitForExistence(timeout: 5))
        itemField.typeText("Milk")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["fridgeSummary"].label.contains("1"))
        snapshot("dashboard-one-item")

        app.buttons["fridgeSummary"].tap()
        XCTAssertTrue(app.staticTexts["Milk"].waitForExistence(timeout: 5))
        let row = app.staticTexts["Milk"]
        row.coordinate(withNormalizedOffset: CGVector(dx: 1.5, dy: 0.5)).press(forDuration: 0.1, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 4, dy: 0.5)))
        if app.buttons["Used"].waitForExistence(timeout: 2) { app.buttons["Used"].tap() }
        snapshot("inventory-after-used")
        XCTAssertTrue(app.staticTexts["Nothing here yet"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["checkinCard"].tap()
        XCTAssertTrue(app.staticTexts["Daily check-in"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        app.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["Member since"].waitForExistence(timeout: 5))
        snapshot("profile")
    }
}
