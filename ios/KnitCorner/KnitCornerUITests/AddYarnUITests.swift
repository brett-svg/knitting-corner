import XCTest

/// Add Yarn against fake data: a drawn sample label and a fake on-device reader
/// (see UITestSupport.swift), so it runs in the simulator without a camera or Apple Intelligence.
final class AddYarnUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testScanReviewAndSave() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn"]
        app.launch()
        app.tabBars.buttons["Stash"].tap()
        let add = app.buttons["Add Yarn"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()

        let read = app.buttons["readLabel"]
        XCTAssertTrue(read.waitForExistence(timeout: 5))
        snapshot(app, "capture")
        try app.auditAccessibility()
        read.tap()

        // Review: on-device reading, then the Ravelry match.
        XCTAssertTrue(app.staticTexts["Read on your iPhone"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.textFields["Brand"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Brand"].value as? String, "Malabrigo Yarn")
        XCTAssertTrue(app.images["Check this"].exists, "Colorway should be flagged for checking")
        XCTAssertTrue(app.images["From Ravelry"].exists)
        snapshot(app, "review")
        // These sit low on the screen; when the audit enlarges text they're pushed off screen and it
        // reports them as not scaling. testReviewFormAtLargestTextSize shows they do scale.
        try app.auditAccessibility(dynamicTypeFalsePositives: ["Per Skein", "Grams", "Needle size"])

        let save = app.buttons["saveYarn"]
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        save.tap()

        XCTAssertTrue(app.staticTexts["Added to Your Stash"].waitForExistence(timeout: 5))
        snapshot(app, "saved")
        try app.auditAccessibility()
    }

    /// The review form at the largest accessibility text size: nothing essential may be cut off.
    @MainActor
    func testReviewFormAtLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestSignedIn",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Stash"].tap()
        let add = app.buttons["Add Yarn"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        let read = app.buttons["readLabel"]
        for _ in 0..<4 where !read.isHittable { app.swipeUp() }
        read.tap()
        XCTAssertTrue(app.staticTexts["Read on your iPhone"].waitForExistence(timeout: 10))
        snapshot(app, "review-xxxl-top")
        let brand = app.textFields["Brand"]
        for _ in 0..<4 where !brand.exists { app.swipeUp() }
        XCTAssertTrue(brand.exists, "Brand field unreachable at the largest text size")
        snapshot(app, "review-xxxl-fields")
        let perSkein = app.staticTexts["Per Skein"]
        for _ in 0..<3 where !perSkein.isHittable { app.swipeUp() }
        snapshot(app, "review-xxxl-per-skein")
        XCTAssertGreaterThan(perSkein.frame.height, 40, "Per Skein header didn't scale up")

        // The audit's false positives above: prove they scale. Body text at this size is ~50 pt tall.
        let grams = app.staticTexts["Grams"]
        for _ in 0..<6 where !grams.isHittable { app.swipeUp() }
        XCTAssertTrue(grams.isHittable, "Grams unreachable at the largest text size")
        XCTAssertGreaterThan(grams.frame.height, 40, "Grams didn't scale up")
        snapshot(app, "review-xxxl-grams")
        let needles = app.staticTexts["Needle size"]
        for _ in 0..<4 where !needles.isHittable { app.swipeUp() }
        XCTAssertTrue(needles.isHittable, "Needle size unreachable at the largest text size")
        XCTAssertGreaterThan(needles.frame.height, 40, "Needle size didn't scale up")
    }
}
