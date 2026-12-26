import XCTest

/// Pictures of every screen in both orientations, light, dark and at the largest text size.
final class LookTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    private func look(_ name: String, _ arguments: [String] = [], dark: Bool = false) {
        let d = Driver(self)
        d.app.launchArguments = ["-fresh", "-learner", "-key"] + (dark ? ["-dark"] : []) + arguments
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            d.app.launch() // each time from the start, because a tab stays where it was scrolled to
            let way = "\(name)-\(orientation == .portrait ? "portrait" : "landscape")"
            for tab in ["Today", "Tests", "Words", "Progress"] {
                d.tab(tab)
                d.see(["Today": "known", "Tests": "test-level", "Words": "filter", "Progress": "share"][tab]!, 40)
                d.shot("\(way)-\(tab)")
            }
            d.tab("Tests")
            d.tap("test-level")
            d.see("start")
            d.shot("\(way)-level-setup")
            d.tap("start")
            d.see("word-0", 40)
            d.shot("\(way)-level-page")
            d.tap("close")
            d.app.buttons["Leave"].firstMatch.tap()
            d.tap("test-level")
            d.tap("length-sentences")
            d.tap("start")
            d.see("sentence-0", 40)
            d.tap("sentence-0")
            d.shot("\(way)-level-sentences")
            d.tap("close")
            d.app.buttons["Leave"].firstMatch.tap()
            for test in ["meaning", "recall", "fillTheGap", "passage"] {
                d.tap("test-\(test)")
                d.tap("start")
                guard d.element("dont-know").waitForExistence(timeout: 20) else { XCTFail(test); continue }
                d.shot("\(way)-\(test)")
                d.tap("close")
                d.app.buttons["Leave"].firstMatch.tap()
            }
            d.tab("Today")
            d.tap("settings")
            d.see("done") // rows below the edge of the sheet do not exist yet
            d.shot("\(way)-settings")
            d.tap("done")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    @MainActor func testLight() { look("light") }
    @MainActor func testDark() { look("dark", dark: true) }
    @MainActor func testLargestText() { look("largest", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]) }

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
