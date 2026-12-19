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
        XCTAssertFalse(app.buttons["dashboardGuide"].exists)
        snapshot("welcome")
        let skater = app.buttons["Make the skater flip"]
        if skater.exists {
            skater.tap()
            snapshot("flip")
        }
        primary.tap()
        XCTAssertTrue(app.staticTexts["Snap your fridge"].waitForExistence(timeout: 5))
        snapshot("scan")
        primary.tap()
        XCTAssertTrue(app.staticTexts["Waste less food"].waitForExistence(timeout: 5))
        app.buttons["Used"].tap()
        XCTAssertTrue(app.staticTexts["Used today"].waitForExistence(timeout: 5))
        snapshot("berries-used")
        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["Expires today"].waitForExistence(timeout: 5))
        snapshot("freshness-demo")
        primary.tap()

        XCTAssertTrue(app.staticTexts["What's your name?"].waitForExistence(timeout: 5))
        XCTAssertFalse(primary.isEnabled)
        let nameField = app.textFields["Your name"]
        nameField.tap()
        nameField.typeText("Rahul Sharma")
        snapshot("name")
        nameField.typeText("\n")

        XCTAssertTrue(app.staticTexts["How old are you?"].waitForExistence(timeout: 5))
        app.buttons["Increase age"].tap()
        snapshot("age")
        primary.tap()

        XCTAssertTrue(app.staticTexts["What's your gender?"].waitForExistence(timeout: 5))
        XCTAssertFalse(primary.isEnabled)
        for choice in ["Female", "Non-binary", "Prefer not to say", "Male"] {
            let option = app.buttons[choice]
            option.tap()
            XCTAssertTrue(option.isSelected)
            XCTAssertTrue(primary.isEnabled)
            snapshot(choice == "Male" ? "gender" : "gender-\(choice)")
        }
        primary.tap()

        XCTAssertTrue(app.staticTexts["Pick your check-in time"].waitForExistence(timeout: 5))
        app.buttons["Morning"].tap()
        XCTAssertTrue(app.buttons["Morning"].isSelected)
        snapshot("check-in")
        primary.tap()
        XCTAssertTrue(app.staticTexts["Answer in one tap"].waitForExistence(timeout: 5))
        snapshot("reminders")
        app.buttons["Not now"].tap()

        XCTAssertTrue(app.staticTexts["You're all set, Rahul Sharma!"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "26 years old")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Male")).firstMatch.exists)
        snapshot("done")
        primary.tap()

        XCTAssertTrue(app.staticTexts["Hi, Rahul"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dashboardGuide"].waitForExistence(timeout: 5))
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
        let actions = app.buttons["Actions for Milk"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        actions.tap()
        app.buttons["Used"].tap()
        XCTAssertTrue(app.staticTexts["Nothing here yet"].waitForExistence(timeout: 5))
        snapshot("inventory-after-used")
        app.navigationBars.buttons.firstMatch.tap()

        app.buttons["checkinCard"].tap()
        XCTAssertTrue(app.staticTexts["Daily check-in"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        app.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["Member since"].waitForExistence(timeout: 5))
        snapshot("profile")
    }

    @MainActor
    func testDemoScanRestocksWithoutChangingInventory() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()

        let demo = app.buttons["demoScan"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10))
        let summary = app.buttons["fridgeSummary"]
        let original = summary.label
        demo.tap()

        let replay = app.buttons["replayDemoScan"]
        let count = app.staticTexts["demoScanCount"]
        let first = app.staticTexts["demoGrocery-0"]
        XCTAssertTrue(replay.waitForExistence(timeout: 10))
        XCTAssertEqual(count.label, "9 of 9 added")
        let firstName = first.label
        snapshot("demo-scan-results")
        replay.tap()
        let skip = app.buttons["skipDemoScan"]
        if skip.waitForExistence(timeout: 1) { skip.tap() }
        XCTAssertTrue(replay.waitForExistence(timeout: 10))
        XCTAssertEqual(count.label, "9 of 9 added")
        XCTAssertNotEqual(first.label, firstName)
        app.buttons["closeDemoScan"].tap()
        XCTAssertTrue(summary.wait(for: \.label, toEqual: original, timeout: 5))
        XCTAssertTrue(app.buttons["dashboardGuide"].exists)
    }

    @MainActor
    func testGuideOpensEditorThenShowsWhatToUseFirst() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()

        let guide = app.buttons["dashboardGuide"]
        let shortcut = app.buttons["guideShortcut"]
        XCTAssertTrue(guide.waitForExistence(timeout: 10))
        guide.tap()
        XCTAssertTrue(shortcut.wait(for: \.label, toEqual: "Add an item", timeout: 5))
        app.buttons["How do I mark food as used?"].tap()
        XCTAssertTrue(shortcut.wait(for: \.label, toEqual: "Open my fridge", timeout: 5))
        app.buttons["How do I add groceries?"].tap()
        XCTAssertTrue(shortcut.wait(for: \.label, toEqual: "Add an item", timeout: 5))
        snapshot("guide-getting-started")
        shortcut.tap()

        let name = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Yogurt\n")
        app.buttons["Tomorrow"].tap()
        app.buttons["Add"].tap()

        XCTAssertTrue(app.buttons["Actions for Yogurt"].waitForExistence(timeout: 5))
        guide.tap()
        XCTAssertTrue(shortcut.wait(for: \.label, toEqual: "See what's expiring", timeout: 5))
        snapshot("guide-use-first")
        shortcut.tap()
        XCTAssertTrue(app.buttons["editItem-Yogurt"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.segmentedControls.buttons["Soon"].isSelected)
        XCTAssertTrue(guide.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testReplayLeavesSavedProfileAlone() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        let primary = app.buttons["primaryButton"]
        XCTAssertTrue(app.buttons["Profile"].waitForExistence(timeout: 10))
        app.buttons["Profile"].tap()
        app.buttons["Replay onboarding"].tap()

        for title in ["Welcome to Fridgely", "Snap your fridge", "Waste less food"] {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
            primary.tap()
        }
        let name = app.textFields["Your name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Sam\n")
        XCTAssertTrue(app.buttons["Increase age"].waitForExistence(timeout: 5))
        primary.tap()
        app.buttons["Female"].tap()
        primary.tap()
        app.buttons["Noon"].tap()
        primary.tap()
        XCTAssertTrue(app.staticTexts["Answer in one tap"].waitForExistence(timeout: 5))
        primary.tap()
        XCTAssertTrue(app.staticTexts["You're all set, Sam!"].waitForExistence(timeout: 5))
        XCTAssertEqual(primary.label, "Finish preview")
        primary.tap()
        XCTAssertTrue(app.staticTexts["Taylor"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Hi, Taylor"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testInventoryTracksQuantityExpiryAndEdits() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        let add = app.buttons["Add item"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let name = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Add"].isEnabled)
        name.typeText("Eggs\n")
        app.buttons["Increase quantity"].tap()
        app.buttons["Tomorrow"].tap()
        snapshot("item-editor")
        app.buttons["Add"].tap()

        let summary = app.buttons["fridgeSummary"]
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "In your fridge, 2 items", timeout: 5))
        XCTAssertTrue(app.buttons["Actions for Eggs"].waitForExistence(timeout: 5))
        snapshot("dashboard-use-first")
        summary.tap()

        let eggs = app.buttons["editItem-Eggs"]
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Fresh"].tap()
        XCTAssertTrue(app.buttons["Show all items"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Soon"].tap()
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        snapshot("inventory-soon")
        eggs.tap()
        app.buttons["1 week"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        app.segmentedControls.buttons["Fresh"].tap()
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))

        eggs.tap()
        app.buttons["Increase quantity"].tap()
        app.buttons["Cancel"].tap()
        app.buttons["Actions for Eggs"].tap()
        app.buttons["Use one"].tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "In your fridge, 1 item", timeout: 5))
        XCTAssertFalse(app.buttons["Actions for Eggs"].exists)
    }

    @MainActor
    func testRecipeDeductsOnlyAfterCookingAndSupportsUndo() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_RECIPES"] = """
        {"recipes":[{"title":"Scrambled eggs","minutes":5,"steps":["Cook until set."],
        "ingredients":[{"index":0,"name":"Eggs","quantity":2,"unit":""}]}]}
        """
        app.launch()
        let add = app.buttons["Add item"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let name = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Eggs\n")
        app.buttons["Increase quantity"].tap()
        app.buttons["Increase quantity"].tap()
        app.buttons["Add"].tap()

        let summary = app.buttons["fridgeSummary"]
        let recipes = app.buttons["findRecipes"]
        let cook = app.buttons["cookRecipe"]
        let undo = app.buttons["undoChanges"]
        for action in ["review", "undo", "cook"] {
            XCTAssertTrue(recipes.waitForExistence(timeout: 5))
            recipes.tap()
            XCTAssertTrue(cook.waitForExistence(timeout: 5))
            if action != "review" {
                if !cook.isHittable { app.swipeUp() }
                cook.tap()
                XCTAssertTrue(undo.waitForExistence(timeout: 5))
                if action == "undo" {
                    undo.tap()
                    XCTAssertTrue(cook.waitForExistence(timeout: 5))
                }
            }
            app.buttons["Done"].tap()
            let expected = action == "cook" ? "In your fridge, 1 item" : "In your fridge, 3 items"
            XCTAssertTrue(summary.wait(for: \.label, toEqual: expected, timeout: 5))
        }
    }

    @MainActor
    func testMeasuredPackageCountsOnce() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        let add = app.buttons["Add item"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let name = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Rice\n")
        app.buttons["Increase quantity"].tap()
        app.buttons["itemUnit"].tap()
        app.buttons["kg"].tap()
        app.buttons["Add"].tap()
        let summary = app.buttons["fridgeSummary"]
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "In your fridge, 1 item", timeout: 5))
        summary.tap()
        let rice = app.buttons["editItem-Rice"]
        XCTAssertTrue(rice.waitForExistence(timeout: 5))
        XCTAssertTrue(rice.label.contains("2 kg"))
        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("milk")
        XCTAssertTrue(rice.waitForNonExistence(timeout: 5))
    }
}
