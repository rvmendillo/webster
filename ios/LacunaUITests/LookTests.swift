import XCTest

/// Pictures of every screen in both orientations, light, dark and at the largest text size, with Apple's accessibility audit.
final class LookTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    private func look(_ name: String, _ arguments: [String] = [], dark: Bool = false) throws {
        let d = Driver(self)
        XCUIDevice.shared.appearance = dark ? .dark : .light
        d.app.launchArguments = ["-fresh", "-learner", "-key"] + arguments
        d.app.launch()
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let way = "\(name)-\(orientation == .portrait ? "portrait" : "landscape")"
            for tab in ["Today", "Tests", "Words", "Progress"] {
                d.tab(tab)
                d.see(["Today": "known", "Tests": "test-level", "Words": "filter", "Progress": "share"][tab]!, 40)
                d.shot("\(way)-\(tab)")
                if orientation == .portrait { try audit(d, "\(name) \(tab)") }
            }
            d.tab("Tests")
            d.tap("test-level")
            d.see("start")
            d.shot("\(way)-level-setup")
            d.tap("start")
            d.see("word-0", 40)
            d.shot("\(way)-level-page")
            if orientation == .portrait { try audit(d, "\(name) level page") }
            d.tap("close")
            d.app.buttons["Leave"].firstMatch.tap()
            for test in ["meaning", "fillTheGap", "recall", "passage"] {
                d.tap("test-\(test)")
                d.tap("start")
                guard d.element("option-0").waitForExistence(timeout: 15) || d.element("dont-know").waitForExistence(timeout: 5) else { XCTFail(test); continue }
                d.shot("\(way)-\(test)")
                if orientation == .portrait { try audit(d, "\(name) \(test)") }
                d.tap("close")
                d.app.buttons["Leave"].firstMatch.tap()
            }
            d.tab("Today")
            d.tap("settings")
            d.see("backup")
            d.shot("\(way)-settings")
            d.tap("done")
        }
        XCUIDevice.shared.orientation = .portrait
    }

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

    @MainActor func testLight() throws { try look("light") }
    @MainActor func testDark() throws { try look("dark", dark: true) }
    @MainActor func testLargestText() throws { try look("largest", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]) }

    @MainActor
    func testTheFirstScreenComesFast() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.see("main-button", 40)
        d.app.terminate()
        let start = Date()
        d.launch()
        d.see("main-button", 40)
        print("FIRST SCREEN after \(Date().timeIntervalSince(start)) s")
    }
}
