import XCTest

final class KnitCornerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchSignedOut() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession"]
        app.launch()
        return app
    }

    @MainActor
    func testSignInScreenIsAccessible() throws {
        let app = launchSignedOut()
        XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.secureTextFields["Password"].exists)
        try app.performAccessibilityAudit { issue in
            print("AUDIT-ISSUE: \(issue.compactDescription) | \(issue.detailedDescription) | element: \(issue.element?.label ?? "nil") \(issue.element?.elementType.rawValue ?? 0)")
            return false
        }
    }

    @MainActor
    func testSubmittingAnEmptyFormExplainsWhatsMissing() throws {
        let app = launchSignedOut()
        let submit = app.buttons["submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 10))

        submit.tap()
        XCTAssertTrue(app.staticTexts["Enter your email address."].waitForExistence(timeout: 2))

        let email = app.textFields["Email"]
        email.tap()
        email.typeText("knitter@example.com")
        submit.tap()
        XCTAssertTrue(app.staticTexts["Enter your password."].waitForExistence(timeout: 2))
    }
}
