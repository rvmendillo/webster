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

    /// The first option of a question, right or wrong, and the right one. Only the build for UI tests names it.
    private var firstOption: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'option-0'")).firstMatch }
    private var rightOption: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'option-' AND identifier ENDSWITH '-right'")).firstMatch }

    /// A question is on the screen.
    var isAsking: Bool { element("dont-know").exists || firstOption.exists }

    /// Prints what is on the screen, once for each failure. The log of a run is often all there is to read.
    private func explain(_ what: String) {
        print("\nTREE \(what)")
        for line in app.debugDescription.split(separator: "\n").prefix(160) { print("TREE \(line.prefix(220))") }
    }

    @discardableResult
    func see(_ id: String, _ seconds: Double = 25, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(id), isThere = found.waitForExistence(timeout: seconds)
        if !isThere { explain(id) }
        XCTAssertTrue(isThere, "“\(id)” is not on the screen", file: file, line: line)
        return found
    }

    /// Taps an element, and scrolls to it first. A lazy grid does not have an element before it is near the screen.
    func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let found = element(id)
        if found.waitForExistence(timeout: 10), isFree(found) { return found.tap() }
        for _ in 0..<12 where !isFree(found) { app.swipeUp() }
        for _ in 0..<14 where !isFree(found) { app.swipeDown() }
        see(id, 5, file: file, line: line).tap()
    }

    /// On the screen, and not under the tab bar.
    private func isFree(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let bar = app.tabBars.firstMatch
        return !(bar.exists && bar.isHittable && bar.frame.intersects(element.frame))
    }

    func tab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        if button.waitForExistence(timeout: 15) { return button.tap() }
        // on a wide iPad the tabs can be rows of a sidebar
        let row = app.cells.containing(NSPredicate(format: "label == %@", name)).firstMatch, isThere = row.waitForExistence(timeout: 15)
        if !isThere { explain("the \(name) tab") }
        XCTAssertTrue(isThere, "the \(name) tab", file: file, line: line)
        if isThere { row.tap() }
    }

    /// Answers the question on the screen, whatever its kind, and goes on. False when there is no question.
    /// `right`: with the right option. Otherwise with the first one, whatever it is.
    @discardableResult
    func answer(right: Bool = false) -> Bool {
        let first = right ? rightOption : firstOption, giveUp = element("dont-know")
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
        let isGone = element("verdict").waitForNonExistence(withTimeout: 10)
        if !isGone { explain("the answered question") }
        XCTAssertTrue(isGone, "the answered question stays on the screen")
        return isGone
    }

    func shot(_ name: String) {
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
    }
}
