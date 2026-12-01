import XCTest

extension XCUIApplication {
    /// Runs Apple's accessibility audit and prints each issue with the element's label and frame
    /// (search the test log for "AUDIT-ISSUE"). The audit itself often names only
    /// "SwiftUI.AccessibilityNode", which isn't enough to find the problem.
    ///
    /// One exception: issues on elements under or below the floating tab bar are ignored. iOS 26
    /// scrolls content beneath the translucent bar by design (and below it off screen), and the audit
    /// then measures text mid-scroll. Audit screens at rest, before scrolling.
    ///
    /// `dynamicTypeFalsePositives`: labels of elements the audit wrongly reports as not scaling.
    /// Only add one after proving it scales (see `testReviewFormAtLargestTextSize`).
    /// `contrastFalsePositives`: labels the audit wrongly fails for contrast. Liquid Glass toolbar
    /// buttons trip it ("Contrast failed for SwiftUI.AccessibilityNode") even with black text on
    /// near-white glass. Only add one after checking the element screenshot in the .xcresult.
    /// `skipping`: audit types not to run, for screens checked another way. Text size on long,
    /// scrolling screens is checked with `ios/scripts/screens.sh light xxxl` instead: the audit
    /// flags whatever happens to sit low on screen there.
    func auditAccessibility(dynamicTypeFalsePositives: Set<String> = [],
                            contrastFalsePositives: Set<String> = [],
                            clippedFalsePositives: Set<String> = [],
                            skipping: XCUIAccessibilityAuditType = []) throws {
        let tabBar = tabBars.firstMatch
        // Only when the tab bar is actually on screen: behind a sheet it still "exists".
        let tabBarFrame = tabBar.exists && tabBar.isHittable ? tabBar.frame : .null
        try performAccessibilityAudit(for: XCUIAccessibilityAuditType.all.subtracting(skipping)) { issue in
            let element = issue.element
            let frame = element?.frame ?? .null
            let underTabBar = !tabBarFrame.isNull
                && (frame.intersects(tabBarFrame) || frame.minY >= tabBarFrame.minY)
            print("AUDIT-ISSUE: \(issue.compactDescription) [type \(issue.auditType.rawValue)] | label=\(element?.label ?? "nil") "
                + "frame=\(NSCoder.string(for: frame))\(underTabBar ? " (ignored: under tab bar)" : "")")
            let label = element?.label ?? ""
            let knownFalsePositive =
                (issue.auditType == .dynamicType && dynamicTypeFalsePositives.contains(label))
                || (issue.auditType == .contrast && contrastFalsePositives.contains(label))
                || (issue.auditType == .textClipped && clippedFalsePositives.contains(label))
            // Text-size checks on an element that isn't on screen (no frame) can't be measured;
            // the largest-text-size tests check those screens by scrolling to them instead.
            let offScreen = issue.auditType == .dynamicType && (frame.isNull || frame.isInfinite || frame.isEmpty)
            return underTabBar || knownFalsePositive || offScreen
        }
    }
}
