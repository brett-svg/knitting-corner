import XCTest

/// Runs against the app's fake signed-in mode (`-uiTestSignedIn`), so no account or network is needed.
final class MainTabUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchSignedIn() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn"]
        app.launch()
        return app
    }

    @MainActor
    func testEveryTabOpensAndIsAccessible() throws {
        let app = launchSignedIn()
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10))

        // Home loads stats through the (fake) API, proving the token is sent.
        XCTAssertTrue(app.staticTexts["Skeins, 42"].waitForExistence(timeout: 5))
        try app.performAccessibilityAudit()

        for (tab, title) in [("Stash", "Stash"), ("Projects", "Projects"),
                             ("Patterns", "Patterns"), ("Tools", "Tools")] {
            tabBar.buttons[tab].tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), "\(tab) didn't open")
            try app.performAccessibilityAudit()
        }
    }

    @MainActor
    func testSignOutFromTheAccountSheet() throws {
        let app = launchSignedIn()
        let account = app.navigationBars.buttons["Account"]
        XCTAssertTrue(account.waitForExistence(timeout: 10))
        account.tap()

        XCTAssertTrue(app.staticTexts["Email, knitter@example.com"].waitForExistence(timeout: 5))
        app.buttons["Sign Out"].tap()
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 5))
    }

    /// Regression: a re-running launch task used to rebuild the tabs and jump back to Home.
    @MainActor
    func testSelectedTabStaysPut() throws {
        let app = launchSignedIn()
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10))
        tabBar.buttons["Tools"].tap()
        XCTAssertTrue(app.navigationBars["Tools"].waitForExistence(timeout: 5))

        Thread.sleep(forTimeInterval: 3)
        XCTAssertTrue(app.navigationBars["Tools"].exists, "The app switched away from Tools by itself")
        XCTAssertTrue(tabBar.buttons["Tools"].isSelected)
    }
}
