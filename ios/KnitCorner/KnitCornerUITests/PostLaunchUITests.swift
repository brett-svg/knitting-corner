import XCTest

/// The features added after launch: row counter, What Can I Make?, Count a Batch and Move to Bin,
/// against the fake signed-in data (`-uiTestSignedIn`).
final class PostLaunchUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(tab: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn"]
        app.launch()
        let button = app.tabBars.buttons[tab]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.tap()
        return app
    }

    /// The new screens at the largest accessibility text size, for a look in the screenshots.
    @MainActor
    func testLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn", "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Projects"].tap()
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Featherweight Cardigan'")).firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 10))
        project.tap()
        let counter = app.buttons["rowCounter"]
        for _ in 0..<5 where !counter.isHittable { app.swipeUp() }
        counter.tap()
        XCTAssertTrue(app.buttons["Add a row"].waitForExistence(timeout: 5))
        snapshot(app, "xxxl-row-counter")
        try app.auditAccessibility(skipping: .dynamicType)
        app.buttons["Done"].tap()

        app.terminate()
        app.launchArguments += ["-startTab", "patterns"]
        app.launch()
        let make = app.buttons["What Can I Make?"]
        XCTAssertTrue(make.waitForExistence(timeout: 10))
        make.tap()
        XCTAssertTrue(app.staticTexts["Combine"].waitForExistence(timeout: 10))
        snapshot(app, "xxxl-what-can-i-make")
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testRowCounterCountsAndSaves() throws {
        let app = launch(tab: "Projects")
        let project = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Featherweight Cardigan'")).firstMatch
        XCTAssertTrue(project.waitForExistence(timeout: 10))
        project.tap()
        let counter = app.buttons["rowCounter"]
        XCTAssertTrue(counter.waitForExistence(timeout: 10))
        XCTAssertTrue(counter.label.contains("42"), "Row count from the server: \(counter.label)")
        counter.tap()
        let add = app.buttons["Add a row"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        add.tap()
        XCTAssertEqual(add.value as? String, "Row 44")
        snapshot(app, "row-counter")
        try app.auditAccessibility()
        app.buttons["Done"].tap()
        // Closing saves; the project screen shows the new count.
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Row 44'")).firstMatch
            .waitForExistence(timeout: 10))
    }

    @MainActor
    func testWhatCanIMakeShowsLibraryAndRavelry() throws {
        let app = launch(tab: "Patterns")
        app.buttons["What Can I Make?"].tap()
        XCTAssertTrue(app.staticTexts["Simple Ribbed Hat"].waitForExistence(timeout: 10), "No Ravelry ideas")
        snapshot(app, "what-can-i-make")
        // On iOS 27.2 the Dynamic Type check flags a different standard List row each run (even a
        // system Toggle), so it's skipped here; testLargestTextSize looks at these screens instead.
        try app.auditAccessibility(skipping: .dynamicType)
    }

    @MainActor
    func testCountABatchShowsItsSkeins() throws {
        let app = launch(tab: "Home")
        let batch = app.buttons["Count a Batch"]
        for _ in 0..<3 where !batch.isHittable { app.swipeUp() }
        batch.tap()
        let haul = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Retreat haul'")).firstMatch
        XCTAssertTrue(haul.waitForExistence(timeout: 10))
        snapshot(app, "batch-list")
        haul.tap()
        XCTAssertTrue(app.buttons["commitBatch"].waitForExistence(timeout: 10))
        snapshot(app, "batch")
        try app.auditAccessibility(skipping: .dynamicType)  // see testWhatCanIMake…
        app.buttons["commitBatch"].tap()
        XCTAssertTrue(app.alerts["Added to Your Stash"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testMoveSelectedYarnToABin() throws {
        let app = launch(tab: "Stash")
        let cards = app.buttons.matching(NSPredicate(format: "label CONTAINS ' skein'"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 10))
        app.buttons["Sort and Filter"].tap()
        app.buttons["Select Yarn"].tap()
        XCTAssertFalse(app.buttons["moveToBin"].exists, "Nothing to move until yarn is picked")
        // The first card fully on screen (lower ones sit behind the tab bar).
        let yarn = try XCTUnwrap(cards.allElementsBoundByIndex.first { $0.isHittable })
        yarn.tap()
        XCTAssertTrue(app.staticTexts["1 yarn selected"].waitForExistence(timeout: 5))
        snapshot(app, "select")
        app.buttons["moveToBin"].tap()
        app.buttons["No Bin"].tap()
        // Done moving: Select mode ends.
        XCTAssertTrue(app.buttons["moveToBin"].waitForNonExistence(timeout: 10))
    }
}
