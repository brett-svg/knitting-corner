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
    func auditAccessibility(dynamicTypeFalsePositives: Set<String> = []) throws {
        let tabBar = tabBars.firstMatch
        // Only when the tab bar is actually on screen: behind a sheet it still "exists".
        let tabBarFrame = tabBar.exists && tabBar.isHittable ? tabBar.frame : .null
        try performAccessibilityAudit { issue in
            let element = issue.element
            let frame = element?.frame ?? .null
            let underTabBar = !tabBarFrame.isNull
                && (frame.intersects(tabBarFrame) || frame.minY >= tabBarFrame.minY)
            print("AUDIT-ISSUE: \(issue.compactDescription) [type \(issue.auditType.rawValue)] | label=\(element?.label ?? "nil") "
                + "frame=\(NSCoder.string(for: frame))\(underTabBar ? " (ignored: under tab bar)" : "")")
            let knownFalsePositive = issue.auditType == .dynamicType
                && dynamicTypeFalsePositives.contains(element?.label ?? "")
            return underTabBar || knownFalsePositive
        }
    }
}
