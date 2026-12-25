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
            d.scroll(down: true)
            try audit(d, "\(name) \(tab), lower")
        }
        d.tap("test-level", above: true)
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
            // the system dims and blurs the page beyond the edge of its bars: 60 points above the tab bar, as its overlay shows, and less below
            // the title; the keyboard has its suggestions above it
            let edge: CGFloat = switch bar.elementType {
            case .keyboard, .tabBar: 60
            case .navigationBar: 40
            default: 16
            }
            if bar.frame.midY > screen.midY { bottom = min(bottom, bar.frame.minY - edge) } else { top = max(top, bar.frame.maxY + edge) }
        }
        let free = top...max(top, bottom)
        let began = Date()
        // one kind at a time, because a slow simulator does not finish them all before the audit gives up
        var kinds: [XCUIAccessibilityAuditType] = [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait]
        // For clipped text the audit changes the text size of the running app. On iPad the system's own floating tab bar can then work without
        // end, so there only the screens without that bar are audited, at the largest size. The pictures of LookTests show the others.
        let hasTabBar = ["Today", "Words", "Progress", "Tests"].contains { place.contains($0) }
        // With the keyboard on the screen, larger text grows down behind it and counts as clipped. There the largest size itself is audited.
        let isSmallAboveKeyboard = d.app.keyboards.firstMatch.exists && !place.hasPrefix("largest")
        if !isSmallAboveKeyboard, UIDevice.current.userInterfaceIdiom == .phone || place.hasPrefix("largest") && !hasTabBar { kinds.append(.textClipped) }
        for kind in kinds {
            print("\nAUDIT NOW \(place): \(kind.rawValue)") // the last of these in the log names the audit that never came back
            var found = try problems(d, kind, in: free)
            // a real problem is there each time; one that comes from a screen that was still being drawn is not
            if !found.isEmpty { found.formIntersection(try problems(d, kind, in: free)) }
            for problem in found.sorted() {
                print("\nAUDIT \(place): \(problem) in \(free)")
                XCTFail("\(place): \(problem)")
            }
        }
        print("\nAUDIT TIME \(place): \(Int(Date().timeIntervalSince(began))) s")
    }

    /// What the audit finds, each in one line. It gets three tries.
    @MainActor
    private func problems(_ d: Driver, _ kind: XCUIAccessibilityAuditType, in free: ClosedRange<CGFloat>) throws -> Set<String> {
        for attempt in 1...3 {
            var found = Set<String>()
            do {
                try d.app.performAccessibilityAudit(for: kind) { issue in
                    guard let element = issue.element else { return true }
                    if [.navigationBar, .tabBar, .searchField, .keyboard, .key].contains(element.elementType) { return true }
                    if element.identifier != "next", element.frame.minY < free.lowerBound || element.frame.maxY > free.upperBound { return true }
                    let label = element.label.replacingOccurrences(of: "\n", with: " ").prefix(60)
                    found.insert("\(issue.compactDescription) | \(element.elementType.rawValue) \(element.identifier) \(label) | \(element.frame)")
                    return true // counted here, because one look is not enough to call it a problem
                }
                return found
            } catch let error as NSError where [-56, 1000].contains(error.code) && attempt < 3 {
                print("\nAUDIT AGAIN after \(error.code)") // "Audit failed to complete in time", or "Timed out while running accessibility audit"
            }
        }
        return []
    }
}
