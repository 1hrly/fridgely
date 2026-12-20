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
    private func assertWelcome(in app: XCUIApplication) {
        XCTAssertTrue(app.buttons["primaryButton"].wait(for: \.label, toEqual: "Get Started", timeout: 10))
        XCTAssertTrue(app.staticTexts["Use every grocery before it goes bad."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Fridgely"].exists)
        XCTAssertFalse(app.staticTexts["Who are you cooking for?"].exists)
        XCTAssertFalse(app.buttons["dashboardGuide"].exists)
    }

    @MainActor
    private func microwaveSwitch(in app: XCUIApplication) -> XCUIElement {
        let microwave = app.switches["Microwave"].firstMatch
        for _ in 0..<3 where !microwave.isHittable { app.swipeUp() }
        XCTAssertTrue(microwave.isHittable)
        return microwave
    }

    @MainActor
    private func personalizeOnCompletion(in app: XCUIApplication) {
        let preferences = app.buttons["Personalize my kitchen"]
        XCTAssertTrue(preferences.waitForExistence(timeout: 5))
        if !preferences.isHittable { app.swipeUp() }
        preferences.tap()
        let microwave = microwaveSwitch(in: app)
        microwave.tap()
        XCTAssertEqual(microwave.value as? String, "1")
        XCTAssertTrue(app.buttons["primaryButton"].isHittable)
    }

    @MainActor
    func testSkipTourAndEditKitchenFromProfile() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
        assertWelcome(in: app)
        app.buttons["Skip tour"].tap()
        XCTAssertTrue(app.staticTexts["My fridge"].waitForExistence(timeout: 5))
        app.buttons["Profile"].tap()
        let kitchen = app.buttons["My kitchen"]
        XCTAssertTrue(kitchen.waitForExistence(timeout: 5))
        kitchen.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Guided kitchen setup"].exists)
        microwaveSwitch(in: app).tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(kitchen.waitForExistence(timeout: 5))
        app.buttons["Replay onboarding"].tap()
        assertWelcome(in: app)
        app.buttons["Close preview"].tap()
        XCTAssertTrue(kitchen.waitForExistence(timeout: 5))
        kitchen.tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertEqual(microwaveSwitch(in: app).value as? String, "1")
    }

    @MainActor
    func testRepeatWasteSurvivesRemovalAndOffersSwap() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        for _ in 0..<2 {
            XCTAssertTrue(app.buttons["Add item"].waitForExistence(timeout: 8))
            app.buttons["Add item"].tap()
            let field = app.textFields["Name, e.g. Milk"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.typeText("Spinach\n")
            app.buttons["Tomorrow"].tap()
            app.buttons["Add"].tap()
            let menu = app.buttons["Actions for Spinach"]
            XCTAssertTrue(menu.waitForExistence(timeout: 5))
            menu.tap()
            app.buttons["Tossed"].tap()
            XCTAssertTrue(menu.waitForNonExistence(timeout: 5))
        }
        app.buttons["groceryList"].tap()
        XCTAssertTrue(app.staticTexts["Tossed 2 times. Try frozen portions."].waitForExistence(timeout: 5))
    }

    @MainActor
    func testOnboardingCreatesProfileAndShowsDashboard() {
        let app = XCUIApplication()
        let primary = app.buttons["primaryButton"]
        app.launchArguments = ["-uiTesting"]
        app.launch()

        assertWelcome(in: app)
        snapshot("welcome")
        let skater = app.buttons["Make the skater flip"]
        if skater.exists {
            skater.tap()
            snapshot("flip")
        }
        primary.tap()
        #if !IPHONE_PREVIEW
        XCTAssertTrue(app.staticTexts["Snap your fridge"].waitForExistence(timeout: 5))
        snapshot("scan")
        primary.tap()
        #endif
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

        XCTAssertTrue(app.staticTexts["Who are you cooking for?"].waitForExistence(timeout: 5))
        snapshot("portions")
        primary.tap()
        XCTAssertTrue(app.buttons["Vegetarian"].waitForExistence(timeout: 5))
        app.buttons["Vegetarian"].tap()
        snapshot("food")
        primary.tap()
        XCTAssertTrue(app.buttons["Confident"].waitForExistence(timeout: 5))
        app.buttons["Back"].tap()
        XCTAssertTrue(app.buttons["Vegetarian"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Vegetarian"].isSelected)
        primary.tap()
        XCTAssertTrue(app.buttons["Confident"].waitForExistence(timeout: 5))
        app.buttons["Confident"].tap()
        snapshot("cooking")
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
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "vegetarian meals")).firstMatch.exists)
        snapshot("done")
        personalizeOnCompletion(in: app)
        snapshot("kitchen-preferences")
        primary.tap()

        XCTAssertTrue(app.staticTexts["Hi, Rahul"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["dashboardGuide"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Add your first grocery"].exists)
        XCTAssertFalse(app.otherElements["expiryStatus"].exists)
        XCTAssertFalse(app.buttons["mealDiary"].exists)
        for id in ["fridgeTab", "groceryList", "scanTab", "mealsTab", "askFridgely"] {
            XCTAssertTrue(app.buttons[id].isHittable)
        }
        XCTAssertFalse(app.buttons["demoScan"].exists)
        XCTAssertTrue(app.buttons["Add item"].isHittable)
        let addFrame = app.buttons["Add item"].frame
        XCTAssertEqual(addFrame.height, 54, accuracy: 0.5)
        snapshot("dashboard-empty")

        app.buttons["Add item"].tap()
        let itemField = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(itemField.waitForExistence(timeout: 5))
        itemField.typeText("Milk")
        app.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["fridgeSummary"].label.contains("1"))
        XCTAssertFalse(app.staticTexts["Add your first grocery"].exists)
        XCTAssertTrue(app.buttons["findRecipes"].exists)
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
        let done = app.buttons["saveCheckin"]
        XCTAssertTrue(done.isHittable)
        snapshot("check-in-editor")
        done.tap()

        app.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts["Member since"].waitForExistence(timeout: 5))
        snapshot("profile")
        app.buttons["My kitchen"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertEqual(microwaveSwitch(in: app).value as? String, "1")
    }

    @MainActor
    func testDemoScanRestocksWithoutChangingInventory() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()

        XCTAssertTrue(app.buttons["scanTab"].waitForExistence(timeout: 10))
        app.buttons["scanTab"].tap()
        let demo = app.buttons["demoScan"]
        XCTAssertTrue(demo.waitForExistence(timeout: 10))
        let summary = app.staticTexts["Scan your fridge"]
        XCTAssertTrue(summary.exists)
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
        XCTAssertTrue(app.buttons["freshness-soon"].isSelected)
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

        assertWelcome(in: app)
        XCTAssertFalse(app.buttons["Skip tour"].exists)
        primary.tap()
        #if !IPHONE_PREVIEW
        XCTAssertTrue(app.staticTexts["Snap your fridge"].waitForExistence(timeout: 5))
        primary.tap()
        #endif
        XCTAssertTrue(app.staticTexts["Waste less food"].waitForExistence(timeout: 5))
        primary.tap()
        let name = app.textFields["Your name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Sam\n")
        XCTAssertTrue(app.buttons["Increase age"].waitForExistence(timeout: 5))
        primary.tap()
        app.buttons["Female"].tap()
        primary.tap()
        let skipQuestions = app.buttons["Skip remaining kitchen questions"]
        XCTAssertTrue(skipQuestions.waitForExistence(timeout: 5))
        skipQuestions.tap()
        XCTAssertTrue(app.buttons["Noon"].waitForExistence(timeout: 5))
        app.buttons["Noon"].tap()
        primary.tap()
        XCTAssertTrue(app.staticTexts["Answer in one tap"].waitForExistence(timeout: 5))
        primary.tap()
        XCTAssertTrue(app.staticTexts["You're all set, Sam!"].waitForExistence(timeout: 5))
        personalizeOnCompletion(in: app)
        XCTAssertEqual(primary.label, "Finish preview")
        primary.tap()
        XCTAssertTrue(app.staticTexts["Taylor"].waitForExistence(timeout: 5))
        app.buttons["My kitchen"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        XCTAssertEqual(microwaveSwitch(in: app).value as? String, "0")
        app.navigationBars.buttons.firstMatch.tap()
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
        app.buttons["freshness-fresh"].tap()
        XCTAssertTrue(app.buttons["Show all items"].waitForExistence(timeout: 5))
        app.buttons["freshness-soon"].tap()
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        snapshot("inventory-soon")
        eggs.tap()
        app.buttons["1 week"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        app.buttons["freshness-fresh"].tap()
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
    private func addEggs(_ count: Int, in app: XCUIApplication) {
        let add = app.buttons["Add item"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let name = app.textFields["Name, e.g. Milk"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Eggs\n")
        for _ in 1..<count { app.buttons["Increase quantity"].tap() }
        app.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func allowAI(in app: XCUIApplication) {
        let allow = app.buttons["Allow & Continue"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        XCTAssertTrue(allow.isHittable)
        allow.tap()
    }

    @MainActor
    func testChatReviewsKitchenAndGroceriesTogether() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_CHAT"] = """
        [{"message":"Review milk and your kitchen settings.","checkinHour":19,
          "changes":[{"index":-1,"item":{"name":"Milk","quantity":1}}],
          "kitchenEdits":{"people":4,"addEquipment":["Oven"],"addPantry":["Oil"],"addAvoid":["Walnuts"]}}]
        """
        app.launch()
        let ask = app.buttons["askFridgely"]
        XCTAssertTrue(ask.waitForExistence(timeout: 8))
        ask.tap()
        let composer = app.descendants(matching: .any)["chatMessage"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        composer.tap()
        composer.typeText("Forgot milk. Save cooking for four, oven, oil, avoid walnuts and check in at 7pm.")
        app.buttons["sendChat"].tap()
        allowAI(in: app)
        let apply = app.buttons["Apply changes"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Cooking for 4"].exists)
        XCTAssertTrue(app.staticTexts["Avoid: Walnuts"].exists)
        func checkMilk(_ present: Bool) {
            app.buttons["chatSearch"].tap()
            XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
            XCTAssertEqual(app.staticTexts["Milk"].exists, present)
            app.buttons["Done"].firstMatch.tap()
        }
        checkMilk(false)
        apply.tap()
        let undo = app.buttons["undoChanges"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        checkMilk(true)
        if !undo.isHittable { app.swipeUp() }
        undo.tap()
        XCTAssertTrue(app.staticTexts["Changes undone"].waitForExistence(timeout: 5))
        checkMilk(false)
        app.buttons["Done"].tap()
        ask.tap()
        XCTAssertTrue(app.staticTexts["Changes undone"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChatOpensComposerAndKeepsFollowUpsThroughReview() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_CHAT"] = """
        [
          {"message":"You cook for **one**.","changes":[]},
          {"message":"I can add two apples for you.","changes":[{"index":-1,"item":{"name":"Apples","quantity":2}}]},
          {"message":"They are no longer in your fridge.","changes":[]}
        ]
        """
        app.launch()
        let ask = app.buttons["askFridgely"]
        XCTAssertTrue(ask.waitForExistence(timeout: 8))
        ask.tap()
        XCTAssertTrue(app.staticTexts["Hi, Taylor!"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["guideShortcut"].exists)
        let composer = app.descendants(matching: .any)["chatMessage"]
        @MainActor func send(_ text: String) {
            XCTAssertTrue(composer.waitForExistence(timeout: 5))
            composer.tap()
            composer.typeText(text)
            app.buttons["sendChat"].tap()
        }
        send("How many people do I cook for?")
        XCTAssertTrue(app.buttons["Not Now"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["chatReply-0"].exists)
        allowAI(in: app)
        let first = app.staticTexts["chatReply-0"]
        XCTAssertTrue(first.wait(for: \.label, toEqual: "You cook for one.", timeout: 5))
        XCTAssertTrue(app.buttons["Copy reply"].exists)
        send("Add two apples for me.")
        let apply = app.buttons["Apply changes"]
        XCTAssertTrue(apply.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["undoChanges"].exists)
        XCTAssertTrue(first.exists)
        snapshot("chat-review")
        apply.tap()
        let undo = app.buttons["undoChanges"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        if !undo.isHittable { app.swipeUp() }
        undo.tap()
        send("Do I still have them?")
        XCTAssertTrue(app.staticTexts["chatReply-2"].wait(for: \.label, toEqual: "They are no longer in your fridge.", timeout: 5))
        XCTAssertTrue(first.exists)
        snapshot("chat-follow-up")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Add your first grocery"].waitForExistence(timeout: 5))
        ask.tap()
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertTrue(first.waitForExistence(timeout: 5))
    }

    @MainActor
    func testDecliningAIKeepsManualInventoryAndSampleAvailable() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_SCAN"] = #"{"message":"Example","changes":[{"index":-1,"item":{"name":"Milk","quantity":1}}]}"#
        app.launch()
        let scan = app.buttons["Scan fridge"]
        XCTAssertTrue(scan.waitForExistence(timeout: 8))
        scan.tap()
        XCTAssertTrue(app.buttons["Not Now"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Apply changes"].exists)
        snapshot("ai-consent")
        app.buttons["Not Now"].tap()
        app.buttons["scanTab"].tap()
        let sample = app.buttons["Try Sample Fridge"]
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        sample.tap()
        let recipes = app.buttons["See sample recipes"]
        XCTAssertTrue(recipes.waitForExistence(timeout: 5))
        if !recipes.isHittable { app.swipeUp() }
        snapshot("sample-fridge")
        recipes.tap()
        XCTAssertTrue(app.staticTexts["Crisp tomato salad"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Done"].tap()
        app.buttons["fridgeTab"].tap()
        XCTAssertTrue(app.staticTexts["Add your first grocery"].waitForExistence(timeout: 5))
        addEggs(2, in: app)
        scan.tap()
        allowAI(in: app)
        XCTAssertTrue(app.buttons["Apply changes"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 2 items", timeout: 5))
        app.buttons["Profile"].tap()
        let revoke = app.buttons["Turn off AI processing"]
        for _ in 0..<3 where !revoke.isHittable { app.swipeUp() }
        XCTAssertTrue(revoke.isHittable)
        revoke.tap()
        app.buttons["Done"].tap()
        scan.tap()
        XCTAssertTrue(app.buttons["Not Now"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Apply changes"].exists)
    }

    @MainActor
    func testUnrelatedPhotoOffersRetryWithoutReview() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_SCAN"] = """
        {"message":"No fridge","fridgeDetected":false,"changes":[]}
        """
        app.launch()
        let scan = app.buttons["Scan fridge"]
        XCTAssertTrue(scan.waitForExistence(timeout: 8))
        scan.tap()
        allowAI(in: app)
        let retry = app.buttons["Try another photo"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Review groceries"].exists)
        XCTAssertFalse(app.buttons["Apply changes"].exists)
        snapshot("scan-miss")
        retry.tap()
        XCTAssertTrue(app.buttons["Choose a photo"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testScanMarkersReviewBeforeApplyingStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_SCAN"] = """
        {"message":"Two groceries","fridgeDetected":true,"changes":[
          {"index":-1,"item":{"name":"Eggs","quantity":6},"bounds":{"left":0.12,"top":0.18,"right":0.33,"bottom":0.37}},
          {"index":-1,"item":{"name":"Milk","quantity":1},"bounds":{"left":0.73,"top":0.17,"right":0.90,"bottom":0.38}}
        ]}
        """
        app.launch()
        let scan = app.buttons["Scan fridge"]
        XCTAssertTrue(scan.waitForExistence(timeout: 8))
        scan.tap()
        allowAI(in: app)
        let tile = app.buttons["scanTile-1"]
        XCTAssertTrue(tile.waitForExistence(timeout: 8))
        XCTAssertTrue(tile.isSelected)
        snapshot("scan-basket")
        tile.tap()
        XCTAssertFalse(tile.isSelected)
        app.buttons["scanPhoto"].tap()
        let eggs = app.buttons["scanMarker-1"]
        let milk = app.buttons["scanMarker-2"]
        let apply = app.buttons["Apply changes"]
        XCTAssertTrue(eggs.waitForExistence(timeout: 5))
        XCTAssertFalse(eggs.isSelected)
        eggs.tap()
        XCTAssertTrue(eggs.isSelected && milk.isSelected)
        XCTAssertLessThan(eggs.frame.midX, milk.frame.midX)
        XCTAssertTrue(app.frame.contains(eggs.frame) && app.frame.contains(milk.frame))
        XCTAssertTrue(apply.isHittable)
        snapshot("scan-review")
        eggs.tap()
        milk.tap()
        XCTAssertFalse(apply.isEnabled)
        milk.tap()
        XCTAssertTrue(apply.isEnabled)
        apply.tap()
        XCTAssertTrue(app.buttons["undoChanges"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 1 item", timeout: 5))
    }

    @MainActor
    func testStoreCheckMatchesWithoutChangingStock() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        addEggs(4, in: app)
        app.buttons["groceryList"].tap()
        let check = app.buttons["storeCheck"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        check.tap()
        let field = app.textFields["storeProduct"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Eggplant\n")
        XCTAssertTrue(app.staticTexts["No matching shelf label"].waitForExistence(timeout: 5))
        app.buttons["Clear product"].tap()
        field.tap()
        field.typeText("Free range eggs\n")
        XCTAssertTrue(app.staticTexts["Already on your shelves"].waitForExistence(timeout: 5))
        snapshot("store-check")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 4 items", timeout: 5))
    }

    @MainActor
    func testCookTimersDoNotConfirmMeal() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_RECIPES"] = """
        {"recipes":[{"title":"Omelet","minutes":5,"steps":["Beat eggs.","Cook until set."],
        "ingredients":[{"index":0,"name":"Eggs","quantity":2,"unit":""}]}]}
        """
        app.launch()
        addEggs(4, in: app)
        app.buttons["findRecipes"].tap()
        allowAI(in: app)
        let cook = app.buttons["Cook mode"]
        XCTAssertTrue(cook.waitForExistence(timeout: 5))
        XCTAssertTrue(cook.isHittable)
        snapshot("dinner-deck")
        cook.tap()
        let start = app.buttons["startCookTimer"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        if !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.buttons["Cancel Step 1 timer"].waitForExistence(timeout: 5))
        let next = app.buttons["Next step"]
        XCTAssertTrue(next.isHittable)
        next.tap()
        let finish = app.buttons["finishCookMode"]
        XCTAssertTrue(finish.waitForExistence(timeout: 5))
        XCTAssertTrue(finish.isHittable)
        snapshot("cook-final-step")
        if !start.isHittable { app.swipeUp() }
        start.tap()
        XCTAssertTrue(app.buttons["Cancel Step 2 timer"].waitForExistence(timeout: 5))
        app.buttons["Cancel Step 1 timer"].tap()
        XCTAssertTrue(app.buttons["Cancel Step 2 timer"].exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 4 items", timeout: 5))
    }

    @MainActor
    func testPulseHalvesStockAndUndoesFinished() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        addEggs(6, in: app)
        app.buttons["fridgePulse"].tap()
        XCTAssertTrue(app.buttons["Finished"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Half left"].isHittable)
        snapshot("fridge-pulse")
        app.buttons["Finished"].tap()
        XCTAssertTrue(app.buttons["Undo last reply"].waitForExistence(timeout: 5))
        app.buttons["Undo last reply"].tap()
        XCTAssertTrue(app.buttons["Half left"].waitForExistence(timeout: 5))
        app.buttons["Half left"].tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 3 items", timeout: 5))
        app.buttons["fridgePulse"].tap()
        XCTAssertTrue(app.staticTexts["Nothing to check right now"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFreezerKeepsStockButExcludesDinner() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launch()
        addEggs(2, in: app)
        XCTAssertTrue(app.buttons["findRecipes"].exists)
        app.buttons["openShelves"].tap()
        let item = app.buttons["shelf-Eggs"]
        XCTAssertTrue(item.waitForExistence(timeout: 5))
        snapshot("my-shelves")
        item.tap()
        let freeze = app.buttons["Move to freezer"]
        XCTAssertTrue(freeze.waitForExistence(timeout: 5))
        if !freeze.isHittable { app.swipeUp() }
        freeze.tap()
        XCTAssertTrue(freeze.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, 2 items", timeout: 5))
        XCTAssertFalse(app.buttons["findRecipes"].exists)
    }

    @MainActor
    func testPlateReviewAndDiaryUndo() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        app.launchEnvironment["TEST_PLATE"] = """
        {"plate":{"title":"Omelet","nutrition":{"calories":210,"protein":14,"carbs":3,"fat":15},
        "ingredients":[{"index":0,"name":"Eggs","quantity":2,"unit":""}]}}
        """
        app.launch()
        addEggs(3, in: app)
        for undo in [true, false] {
            app.buttons["mealsTab"].tap()
            app.buttons["snapPlate"].tap()
            if undo { allowAI(in: app) }
            let log = app.buttons["logPlate"]
            XCTAssertTrue(log.waitForExistence(timeout: 5))
            XCTAssertTrue(log.isHittable)
            if undo { snapshot("plate-review") }
            log.tap()
            XCTAssertTrue(app.buttons["undoChanges"].waitForExistence(timeout: 5))
            if undo { app.buttons["undoChanges"].tap() }
            app.buttons["Done"].tap()
            app.buttons["fridgeTab"].tap()
            let count = undo ? "3 items" : "1 item"
            XCTAssertTrue(app.buttons["fridgeSummary"].wait(for: \.label, toEqual: "In your fridge, \(count)", timeout: 5))
            app.buttons["mealsTab"].tap()
            app.buttons["mealDiary"].tap()
            let title = undo ? "No plates logged on this day. Use Snap plate to add a meal." : "Omelet"
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
            app.navigationBars.buttons.firstMatch.tap()
        }
    }

    @MainActor
    func testLoggingRecentlyCookedPlateDoesNotDeductTwice() {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-testProfile"]
        let portions = #"[{"index":0,"name":"Eggs","quantity":2,"unit":""}]"#
        app.launchEnvironment["TEST_RECIPES"] = """
        {"recipes":[{"title":"Omelet","minutes":5,"steps":["Cook until set."],"ingredients":\(portions)}]}
        """
        app.launchEnvironment["TEST_PLATE"] = """
        {"plate":{"title":"Omelet","nutrition":{"calories":210,"protein":14,"carbs":3,"fat":15},"ingredients":\(portions)}}
        """
        app.launch()
        addEggs(4, in: app)
        app.buttons["findRecipes"].tap()
        allowAI(in: app)
        let cook = app.buttons["cookRecipe"]
        XCTAssertTrue(cook.waitForExistence(timeout: 5))
        if !cook.isHittable { app.swipeUp() }
        cook.tap()
        XCTAssertTrue(app.buttons["undoChanges"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        let summary = app.buttons["fridgeSummary"]
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "In your fridge, 2 items", timeout: 5))
        app.buttons["mealsTab"].tap()
        app.buttons["snapPlate"].tap()
        let log = app.buttons["logPlate"]
        XCTAssertTrue(log.waitForExistence(timeout: 5))
        if !log.isHittable { app.swipeUp() }
        log.tap()
        XCTAssertTrue(app.buttons["undoChanges"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["fridgeTab"].tap()
        XCTAssertTrue(summary.wait(for: \.label, toEqual: "In your fridge, 2 items", timeout: 5))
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
        addEggs(3, in: app)

        let summary = app.buttons["fridgeSummary"]
        let recipes = app.buttons["findRecipes"]
        let cook = app.buttons["cookRecipe"]
        let undo = app.buttons["undoChanges"]
        for action in ["review", "undo", "cook"] {
            XCTAssertTrue(recipes.waitForExistence(timeout: 5))
            recipes.tap()
            if action == "review" { allowAI(in: app) }
            XCTAssertTrue(cook.waitForExistence(timeout: 5))
            if action == "review" {
                app.buttons["Cook mode"].tap()
                XCTAssertTrue(app.buttons["finishCookMode"].waitForExistence(timeout: 5))
            } else {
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
