import XCTest

/// The screen recording App Review asked for: launch, registration, sign-in, the main features and
/// account deletion, on a physical iPhone against the live service. Xcode records UI test runs, so
/// the video comes out of the .xcresult (see ios/scripts/record-walkthrough.sh).
///
/// Skipped unless REVIEW_DEMO_PASSWORD and RECORDING_PASSWORD are set, so the normal suite never
/// touches production. Uses the demo account (kept) and recording@knit.meadors.io (created, then
/// deleted), which must be on the server's allowlist. Signs the phone out of whatever account it had.
final class AppReviewWalkthrough: XCTestCase {
    private let demoEmail = "appreview@knit.meadors.io"
    private let recordingEmail = "recording@knit.meadors.io"
    private var demoPassword = ""
    private var recordingPassword = ""
    /// A handle to the app under test. Each one refers to the same running app.
    @MainActor private var app: XCUIApplication { XCUIApplication() }

    override func setUpWithError() throws {
        let env = ProcessInfo.processInfo.environment
        demoPassword = env["REVIEW_DEMO_PASSWORD"] ?? ""
        recordingPassword = env["RECORDING_PASSWORD"] ?? ""
        try XCTSkipIf(demoPassword.isEmpty || recordingPassword.isEmpty,
                      "Set REVIEW_DEMO_PASSWORD and RECORDING_PASSWORD to record the walkthrough")
        continueAfterFailure = false
        executionTimeAllowance = 600
    }

    /// Long enough for someone watching to see each screen.
    private func pause(_ seconds: Double = 2) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// iOS offers to save passwords after sign-up and sign-in; say no.
    @MainActor private func dismissSystemPrompts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for target in [app, springboard] {
            for label in ["Not Now", "Never for This App", "Don’t Allow"] where target.buttons[label].exists {
                target.buttons[label].tap()
            }
        }
    }

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 10), "\(field) missing")
        field.tap()
        declineStrongPassword()
        field.tap()  // back into the field after closing the password suggestion
        field.typeText(text)
    }

    /// On a new-password field iOS offers a generated "Strong Password". Choose our own instead,
    /// so the known password is the one that's saved.
    @MainActor private func declineStrongPassword() {
        for label in ["Choose My Own Password", "Other Options…", "Other Options...", "Choose My Own Password"] {
            let button = app.buttons[label]
            if button.waitForExistence(timeout: label.hasPrefix("Choose") ? 1.5 : 0.5) { button.tap() }
        }
    }

    @MainActor private func signIn(_ email: String, _ password: String, createAccount: Bool = false) {
        if createAccount { app.buttons["Create Account"].firstMatch.tap() } else { app.buttons["Sign In"].firstMatch.tap() }
        type(email, into: app.textFields["Email"])
        type(password, into: app.secureTextFields["Password"])
        pause(1)
        app.buttons["submit"].tap()
        let tabBar = app.tabBars.firstMatch
        if !tabBar.waitForExistence(timeout: 15) {
            dismissSystemPrompts()
            // Left over from an earlier run: sign in to it instead (the fields keep their text).
            if createAccount, app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'already exists'")).firstMatch.exists {
                app.buttons["Sign In"].firstMatch.tap()
                app.buttons["submit"].tap()
            }
            XCTAssertTrue(tabBar.waitForExistence(timeout: 15), "Didn't get past sign-in for \(email)")
        }
        pause(1)
        dismissSystemPrompts()
    }

    // MARK: Screen recording (iOS's own, from Control Center)

    @MainActor private var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    /// Opens Control Center (swipe down from the top-right corner) and taps Screen Recording.
    @MainActor private func toggleScreenRecording() {
        let sb = springboard
        let start = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.005))
        let end = sb.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.6))
        start.press(forDuration: 0.1, thenDragTo: end)
        let control = sb.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Screen Recording'")).firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 5),
                      "No Screen Recording control in Control Center (add it in Settings › Control Center)")
        control.tap()
    }

    private var isRecording = false

    /// MANUAL_RECORDING=1: the person already started Screen Recording; leave it alone.
    private var recordsItself: Bool { ProcessInfo.processInfo.environment["MANUAL_RECORDING"] != "1" }

    @MainActor private func startScreenRecording() {
        guard recordsItself else { return }
        toggleScreenRecording()
        isRecording = true
        // If a step fails, still stop the recording so the phone isn't left recording.
        addTeardownBlock { @MainActor [weak self] in
            if self?.isRecording == true { self?.stopScreenRecording() }
        }
        pause(4)  // the 3-second countdown
        // Close Control Center.
        XCUIDevice.shared.press(.home)
        pause(1.5)
    }

    @MainActor private func stopScreenRecording() {
        guard recordsItself else { return }
        isRecording = false
        toggleScreenRecording()
        pause(1)
        XCUIDevice.shared.press(.home)
        pause(2)  // "Screen Recording saved to Photos"
    }

    @MainActor private func signOut() {
        app.navigationBars.buttons["Account"].firstMatch.tap()
        let signOut = app.buttons["Sign Out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 5))
        pause(1.5)
        signOut.tap()
        XCTAssertTrue(app.buttons["submit"].waitForExistence(timeout: 10))
        pause(1.5)
    }

    @MainActor private func tab(_ name: String) {
        let button = app.tabBars.buttons[name]
        // The tab bar shrinks while scrolling down; scrolling back up brings it back.
        for _ in 0..<3 where !button.isHittable { app.swipeDown() }
        if !button.isHittable { app.tabBars.firstMatch.tap() }
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No \(name) tab")
        button.tap()
        pause()
    }

    @MainActor private func open(_ labelContains: String) {
        let element = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", labelContains)).firstMatch
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Couldn't find \(labelContains)")
        element.tap()
        pause()
    }

    @MainActor private func back() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        pause(1)
    }

    @MainActor
    func testRecordWalkthrough() throws {
        // 1. Start iOS's screen recording on the Home Screen, then launch the app, signed out.
        XCUIDevice.shared.press(.home)
        pause(1)
        startScreenRecording()
        let launched = app
        launched.launchArguments = ["-resetSession", "-noPasswordAutofill"]
        launched.launch()
        XCTAssertTrue(app.buttons["submit"].waitForExistence(timeout: 20))
        pause(2.5)

        // 2. Register a new account.
        signIn(recordingEmail, recordingPassword, createAccount: true)
        pause(2)

        // 3. Add yarn to the new account (entered by hand: a UI test can't use the camera).
        tab("Stash")
        app.buttons["Add Yarn"].tap()
        let manual = app.buttons["Enter Details Manually"]
        XCTAssertTrue(manual.waitForExistence(timeout: 10))
        pause(1.5)
        manual.tap()
        type("Malabrigo Yarn", into: app.textFields["Brand"])
        type("Rios", into: app.textFields["Yarn"])
        type("Azul Profundo", into: app.textFields["Colorway"])
        pause(1)
        let save = app.buttons["saveYarn"]
        // Scrolling closes the keyboard, which otherwise covers Save.
        app.swipeUp()
        for _ in 0..<4 where !save.isHittable { app.swipeUp() }
        XCTAssertTrue(app.keyboards.count == 0, "Keyboard still covering the form")
        save.tap()
        // If an earlier run left this yarn in the account, the app offers to add skeins to it.
        let addToExisting = app.buttons["addToExisting"]
        if addToExisting.waitForExistence(timeout: 6) {
            pause(1.5)
            addToExisting.tap()
        }
        let saved = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Added to'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 15), "Yarn wasn't saved")
        pause(2)
        app.buttons["Done"].firstMatch.tap()
        pause(2)

        // 4. Sign out, then sign in with the demo account.
        signOut()
        signIn(demoEmail, demoPassword)
        pause(2.5)  // Home: Continue Knitting, Coming Up, Recently Added

        // 5. Stash: browse and open a yarn.
        tab("Stash")
        open("Sage")
        app.buttons["Edit"].tap()
        pause(2.5)
        app.buttons["Cancel"].tap()
        pause(1)
        back()

        // 6. Projects: a project on the needles, with its yarn and pattern.
        tab("Projects")
        open("Sage Watch Cap")
        app.swipeUp()
        pause(2)
        back()

        // 7. Patterns: which stash yarn would work.
        tab("Patterns")
        open("Weekend Watch Cap")
        app.swipeUp()
        pause(2.5)
        back()

        // 8. Tools: needles, hooks, notions and storage bins.
        tab("Tools")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Bins'")).firstMatch.tap()
        pause(2)
        back()

        // 9. Delete the account created in step 2.
        signOut()
        signIn(recordingEmail, recordingPassword)
        app.navigationBars.buttons["Account"].firstMatch.tap()
        let deleteRow = app.buttons["Delete Account"].firstMatch
        XCTAssertTrue(deleteRow.waitForExistence(timeout: 5))
        pause(1.5)
        deleteRow.tap()
        pause(2.5)  // the explanation of what's deleted
        type(recordingPassword, into: app.secureTextFields["Password"])
        app.buttons["deleteAccount"].tap()
        let confirm = app.buttons["Delete Everything"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        pause(1.5)
        confirm.tap()
        XCTAssertTrue(app.buttons["submit"].waitForExistence(timeout: 20), "Didn't return to sign-in after deleting")
        pause(3)
        stopScreenRecording()
    }
}
