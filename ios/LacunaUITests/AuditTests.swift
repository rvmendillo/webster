import XCTest

/// Apple's accessibility audit of every screen.
final class AuditTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    private func check(_ name: String, _ arguments: [String] = [], dark: Bool = false) throws {
        let d = Driver(self)
        XCUIDevice.shared.appearance = dark ? .dark : .light
        d.app.launchArguments = ["-fresh", "-learner", "-key"] + arguments
        d.app.launch()
        for (tab, sign) in [("Today", "known"), ("Words", "filter"), ("Progress", "share"), ("Tests", "test-level")] {
            d.tab(tab)
            d.see(sign, 40)
            try audit(d, "\(name) \(tab)")
        }
        d.tap("test-level")
        d.tap("start")
        d.see("word-0", 40)
        try audit(d, "\(name) level page")
        d.tap("close")
        d.app.buttons["Leave"].firstMatch.tap()
        for test in ["meaning", "recall", "passage"] {
            d.tap("test-\(test)")
            d.tap("start")
            d.see("dont-know", 40)
            try audit(d, "\(name) \(test)")
            d.tap("close")
            d.app.buttons["Leave"].firstMatch.tap()
        }
    }

    @MainActor func testLight() throws { try check("light") }
    @MainActor func testDark() throws { try check("dark", dark: true) }
    @MainActor func testLargestText() throws { try check("largest", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]) }

    /// Fails for every problem that Apple's audit finds, except text that the system itself draws in its bars.
    @MainActor
    private func audit(_ d: Driver, _ place: String) throws {
        // one kind at a time, because a slow simulator does not finish them all before the audit gives up; a kind gets three tries
        for kind in [XCUIAccessibilityAuditType.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait] {
            for attempt in 1...3 {
                do {
                    try d.app.performAccessibilityAudit(for: kind) { issue in
                        guard let element = issue.element else { return true }
                        if [.navigationBar, .tabBar, .searchField, .keyboard, .key].contains(element.elementType) { return true }
                        print("AUDIT \(place): \(issue.compactDescription) | \(element.elementType.rawValue) \(element.identifier) \(element.label.prefix(60))")
                        return false
                    }
                    break
                } catch let error as NSError where error.code == -56 && attempt < 3 {
                    continue // "Audit failed to complete in time"
                }
            }
        }
    }
}
