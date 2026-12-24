import XCTest

/// Pictures of every screen in both orientations, light, dark and at the largest text size.
final class LookTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    @MainActor
    private func look(_ name: String, _ arguments: [String] = [], dark: Bool = false) {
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
            for test in ["meaning", "fillTheGap", "recall", "passage"] {
                d.tap("test-\(test)")
                d.tap("start")
                guard d.element("option-0").waitForExistence(timeout: 15) || d.element("dont-know").waitForExistence(timeout: 5) else { XCTFail(test); continue }
                d.shot("\(way)-\(test)")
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
