import XCTest

/// Stash flows against the fake signed-in data (`-uiTestSignedIn`, see UITestSupport.swift).
final class StashUITests: XCTestCase {
    private let malabrigo = "Azul Profundo, Malabrigo Rios, Worsted, 3 skeins, Reserved"
    private let drops = "Light Pink, Drops Kid-Silk, Lace, 1 skein"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openStash() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn"]
        app.launch()
        let tab = app.tabBars.buttons["Stash"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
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
    func testGridShowsEveryYarnAndIsAccessible() throws {
        let app = openStash()
        XCTAssertTrue(app.buttons[drops].exists, "Singular should read '1 skein'")
        snapshot(app, "grid")
        try app.auditAccessibility()
    }

    @MainActor
    func testWeightChipFilters() throws {
        let app = openStash()
        app.buttons["Lace"].tap()
        XCTAssertTrue(app.buttons[drops].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[malabrigo].waitForNonExistence(timeout: 5))

        app.buttons["All"].tap()
        XCTAssertTrue(app.buttons[malabrigo].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSearchMatchesColorway() throws {
        let app = openStash()
        let search = app.searchFields.firstMatch
        if !search.waitForExistence(timeout: 2) {
            app.scrollViews.firstMatch.swipeDown()
        }
        XCTAssertTrue(search.waitForExistence(timeout: 5), "No search field")
        search.tap()
        search.typeText("sage")
        XCTAssertTrue(app.buttons["Sage, Cascade 220, Worsted, 5 skeins"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons[malabrigo].waitForNonExistence(timeout: 5))
        snapshot(app, "search")
    }

    @MainActor
    func testGroupByWeight() throws {
        let app = openStash()
        app.buttons["Sort and Filter"].tap()
        app.buttons["Group By"].firstMatch.tap()
        app.buttons["Weight"].firstMatch.tap()

        // Thinnest first: the Lace header comes before Worsted.
        let lace = app.staticTexts["Lace"].firstMatch
        let worsted = app.staticTexts["Worsted"].firstMatch
        XCTAssertTrue(lace.waitForExistence(timeout: 5))
        XCTAssertTrue(worsted.exists)
        XCTAssertLessThan(lace.frame.minY, worsted.frame.minY)
        snapshot(app, "grouped-by-weight")
        try app.auditAccessibility()
    }

    @MainActor
    func testPaletteThenDetail() throws {
        let app = openStash()
        app.buttons["Show Palette"].tap()
        let dot = app.buttons["Azul Profundo, Malabrigo Rios"]
        XCTAssertTrue(dot.waitForExistence(timeout: 5))
        snapshot(app, "palette")

        dot.tap()
        XCTAssertTrue(app.navigationBars["Azul Profundo"].waitForExistence(timeout: 5), "Detail didn't open")
        sleep(1)
        snapshot(app, "detail")
        // "Edit" is black on the glass toolbar button (checked in the element screenshot);
        // the audit misreads glass buttons.
        // Long, scrolling screen: text size is checked with `screens.sh light xxxl`.
        try app.auditAccessibility(contrastFalsePositives: ["Edit"], skipping: .dynamicType)
        // The Projects section is below the fold; lists only create rows that are on screen.
        let project = app.staticTexts["Featherweight Cardigan, On the Needles"]
        for _ in 0..<4 where !project.exists { app.swipeUp() }
        XCTAssertTrue(project.waitForExistence(timeout: 5), "Projects using the yarn didn't load")
        snapshot(app, "detail-projects")
    }
}
