import XCTest

extension XCUIApplication {
    /// Runs Apple's accessibility audit and prints each issue with the element's label and frame
    /// (search the test log for "AUDIT-ISSUE"). The audit itself often names only
    /// "SwiftUI.AccessibilityNode", which isn't enough to find the problem.
    ///
    /// One exception: issues on elements under or below the floating tab bar are ignored. iOS 26
    /// scrolls content beneath the translucent bar by design (and below it off screen), and the audit
    /// then measures text mid-scroll. Audit screens at rest, before scrolling.
    func auditAccessibility() throws {
        let tabBar = tabBars.firstMatch
        let tabBarFrame = tabBar.exists ? tabBar.frame : .null
        try performAccessibilityAudit { issue in
            let element = issue.element
            let frame = element?.frame ?? .null
            let underTabBar = !tabBarFrame.isNull
                && (frame.intersects(tabBarFrame) || frame.minY >= tabBarFrame.minY)
            print("AUDIT-ISSUE: \(issue.compactDescription) | label=\(element?.label ?? "nil") "
                + "frame=\(NSCoder.string(for: frame))\(underTabBar ? " (ignored: under tab bar)" : "")")
            return underTabBar
        }
    }
}
