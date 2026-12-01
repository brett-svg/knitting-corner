import XCTest

/// Editing and deleting yarn against the fake signed-in data (`-uiTestSignedIn`). The fake server
/// keeps changes for the run, so these check that edits survive the round trip.
final class EditYarnUITests: XCTestCase {
    private let malabrigo = "Azul Profundo, Malabrigo Rios, Worsted, 3 skeins, Reserved"
    private let drops = "Light Pink, Drops Kid-Silk, Lace, 1 skein"
    private let cascade = "Sage, Cascade 220, Worsted, 5 skeins"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openStash() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn"]
        app.launch()
        app.tabBars.buttons["Stash"].tap()
        XCTAssertTrue(app.buttons[malabrigo].waitForExistence(timeout: 10), "Stash didn't load")
        return app
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testEditColorwayAndSkeins() throws {
        let app = openStash()
        app.buttons[malabrigo].tap()
        XCTAssertTrue(app.navigationBars["Azul Profundo"].waitForExistence(timeout: 5))
        app.buttons["Edit"].tap()

        let colorway = app.textFields["Colorway"]
        XCTAssertTrue(colorway.waitForExistence(timeout: 5))
        XCTAssertEqual(colorway.value as? String, "Azul Profundo")
        snapshot(app, "edit-sheet")
        // Section headers low in the form: same SectionHeader as "Per Skein", proven to scale in
        // AddYarnUITests.testReviewFormAtLargestTextSize.
        try app.auditAccessibility(dynamicTypeFalsePositives: ["Per Skein", "Grams", "Needle size", "In Your Stash"])

        // The text is right-aligned; tap its end so the deletes remove it.
        colorway.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        colorway.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 20) + "Midnight")
        XCTAssertEqual(colorway.value as? String, "Midnight")

        let increment = app.steppers.buttons["Increment"]
        for _ in 0..<6 where !increment.isHittable { app.swipeUp() }
        increment.tap()
        snapshot(app, "edit-changed")

        app.buttons["saveEdits"].tap()
        XCTAssertTrue(app.navigationBars["Midnight"].waitForExistence(timeout: 5), "Detail didn't show the edit")
        XCTAssertTrue(app.staticTexts["4"].exists, "Skein count didn't update")
        snapshot(app, "detail-after-edit")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Midnight, Malabrigo Rios, Worsted, 4 skeins, Reserved"]
            .waitForExistence(timeout: 5), "Grid didn't show the edit after a refresh")
    }

    @MainActor
    func testCancelWithChangesAsksBeforeDiscarding() throws {
        let app = openStash()
        app.buttons[malabrigo].tap()
        app.buttons["Edit"].tap()
        let colorway = app.textFields["Colorway"]
        XCTAssertTrue(colorway.waitForExistence(timeout: 5))
        colorway.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        colorway.typeText("!")

        app.buttons["Cancel"].tap()
        let discard = app.buttons["Discard Changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5), "Cancel lost edits without asking")
        discard.tap()
        XCTAssertTrue(app.navigationBars["Azul Profundo"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeleteFromDetail() throws {
        let app = openStash()
        app.buttons[drops].tap()
        XCTAssertTrue(app.navigationBars["Light Pink"].waitForExistence(timeout: 5))
        app.buttons["More"].tap()
        app.buttons["Delete Yarn"].tap()
        let confirm = app.buttons["Delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snapshot(app, "delete-confirm")
        confirm.tap()

        XCTAssertTrue(app.navigationBars["Stash"].waitForExistence(timeout: 5), "Didn't go back to the stash")
        XCTAssertTrue(app.buttons[drops].waitForNonExistence(timeout: 5), "Deleted yarn still in the grid")
        XCTAssertTrue(app.buttons[malabrigo].exists)
    }

    @MainActor
    func testDeleteFromGridLongPress() throws {
        let app = openStash()
        let card = app.buttons[cascade]
        for _ in 0..<3 where !card.isHittable { app.swipeUp() }
        card.press(forDuration: 1.0)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "No context menu")
        snapshot(app, "context-menu")
        delete.tap()
        let confirm = app.buttons["Delete"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "Deleted yarn still in the grid")
    }
}
