import XCTest

/// What the UI tests share: starting the app, tapping, answering questions, pictures.
@MainActor
struct Driver {
    let app = XCUIApplication()
    let test: XCTestCase

    init(_ test: XCTestCase) { self.test = test }

    func launch(_ arguments: String...) {
        app.launchArguments = arguments
        app.launch()
    }

    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    @discardableResult
    func see(_ id: String, _ seconds: Double = 25, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(id)
        XCTAssertTrue(found.waitForExistence(timeout: seconds), "“\(id)” is not on the screen", file: file, line: line)
        return found
    }

    /// Taps an element, and scrolls to it first when it is below.
    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = see(id, file: file, line: line)
        for _ in 0..<12 where !found.isHittable { app.swipeUp() }
        found.tap()
    }

    func tab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "the \(name) tab", file: file, line: line)
        button.tap()
    }

    /// Answers the question on the screen, whatever its kind, and goes on. False when there is no question.
    @discardableResult
    func answer() -> Bool {
        let first = element("option-0"), giveUp = element("dont-know")
        guard first.waitForExistence(timeout: 3) || giveUp.waitForExistence(timeout: 8) else { return false }
        if first.exists {
            for _ in 0..<6 where !first.isHittable { app.swipeUp() }
            first.tap()
        } else {
            if element("writing").exists { element("writing").typeText("word\n") }
            if giveUp.exists {
                for _ in 0..<6 where !giveUp.isHittable { app.swipeUp() }
                giveUp.tap()
            }
        }
        see("verdict")
        tap("next")
        return true
    }

    func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
    }
}
