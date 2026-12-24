import XCTest

/// Apple's accessibility audit of every screen.
final class AuditTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    private func check(_ name: String, _ arguments: [String] = [], dark: Bool = false) throws {
        let d = Driver(self)
        d.app.launchArguments = ["-fresh", "-learner", "-key"] + (dark ? ["-dark"] : []) + arguments
        d.app.launch()
        for (tab, sign) in [("Today", "known"), ("Words", "filter"), ("Progress", "share"), ("Tests", "test-level")] {
            d.tab(tab)
            d.see(sign, 40)
            try audit(d, "\(name) \(tab)")
            d.app.swipeUp()
            try audit(d, "\(name) \(tab), lower")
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

    /// Fails for every problem that Apple's audit finds, except in the system's bars and keyboard, and in what they cover at that moment.
    @MainActor
    private func audit(_ d: Driver, _ place: String) throws {
        let screen = d.app.frame
        var top = screen.minY, bottom = screen.maxY
        for bar in [d.app.navigationBars.firstMatch, d.app.tabBars.firstMatch, d.app.keyboards.firstMatch, d.element("next")] where bar.exists {
            // glass blurs a little beyond its edge; the keyboard has its suggestions above it
            let edge: CGFloat = bar.elementType == .keyboard ? 60 : 16
            if bar.frame.midY > screen.midY { bottom = min(bottom, bar.frame.minY - edge) } else { top = max(top, bar.frame.maxY + edge) }
        }
        let free = top...max(top, bottom)
        // one kind at a time, because a slow simulator does not finish them all before the audit gives up; a kind gets three tries
        for kind in [XCUIAccessibilityAuditType.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .textClipped, .trait] {
            for attempt in 1...3 {
                do {
                    try d.app.performAccessibilityAudit(for: kind) { issue in
                        guard let element = issue.element else { return true }
                        if [.navigationBar, .tabBar, .searchField, .keyboard, .key].contains(element.elementType) { return true }
                        if element.identifier != "next", element.frame.minY < free.lowerBound || element.frame.maxY > free.upperBound { return true }
                        let label = element.label.replacingOccurrences(of: "\n", with: " ").prefix(60)
                        print("\nAUDIT \(place): \(issue.compactDescription) | \(element.elementType.rawValue) \(element.identifier) \(label) | \(element.frame) in \(free)")
                        return false
                    }
                    break
                } catch let error as NSError where [-56, 1000].contains(error.code) && attempt < 3 {
                    continue // "Audit failed to complete in time", or "Timed out while running accessibility audit"
                }
            }
        }
    }
}
