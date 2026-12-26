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

    /// By identifier alone: `matching(identifier:)` also takes a label, and "next" can be one of the answers.
    func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch }

    /// The first option of a question, right or wrong, and the right one. Only the build for UI tests names it.
    private var firstOption: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'option-0'")).firstMatch }
    private var rightOption: XCUIElement { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'option-' AND identifier ENDSWITH '-right'")).firstMatch }

    /// A question is on the screen.
    var isAsking: Bool { element("dont-know").exists || firstOption.exists }

    /// Prints what is on the screen, once for each failure. The log of a run is often all there is to read.
    func explain(_ what: String) {
        print("\nTREE \(what)")
        let named = app.debugDescription.split(separator: "\n").filter { $0.contains("label:") || $0.contains("identifier:") }
        for line in named.prefix(200) { print("TREE \(line.prefix(220))") }
    }

    @discardableResult
    func see(_ id: String, _ seconds: Double = 25, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let found = element(id), isThere = found.waitForExistence(timeout: seconds)
        if !isThere { explain(id) }
        XCTAssertTrue(isThere, "“\(id)” is not on the screen", file: file, line: line)
        return found
    }

    /// Taps an element, and scrolls to it first. A lazy grid does not have an element before it is near the screen, so the search goes
    /// down and then up, or the other way round with `above`.
    func tap(_ id: String, above: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        let found = element(id)
        if found.waitForExistence(timeout: 10), isFree(found) {
            print("\nTREE tap \(id) at \(found.frame)")
            return found.tap()
        }
        for step in 0..<60 {
            if let spot = freeSpot(of: found) {
                print("\nTREE tap \(id) at \(spot) after \(step) steps")
                return point(spot).tap()
            }
            if found.exists, !found.frame.isEmpty { scroll(down: found.frame.midY > free.midY) } else { scroll(down: (step < 20) != above) }
        }
        see(id, 5, file: file, line: line).tap()
    }

    /// The part of the screen between the bars, or the part of the Settings sheet below its title. On a large screen the sheet stands free,
    /// rows below its edge exist already, and a tap beside it closes it.
    private var free: CGRect {
        let sheet = app.navigationBars["Settings"]
        if sheet.exists {
            let list = app.collectionViews.firstMatch.frame, top = sheet.frame.maxY
            return CGRect(x: list.minX, y: top, width: list.width, height: max(1, list.maxY - top))
        }
        var (top, bottom) = (app.frame.minY, app.frame.maxY)
        let title = app.navigationBars.firstMatch, tabs = app.tabBars.firstMatch
        if title.exists { top = max(top, title.frame.maxY) }
        if tabs.exists, tabs.isHittable, tabs.frame.midY > app.frame.midY { bottom = min(bottom, tabs.frame.minY) }
        return CGRect(x: app.frame.minX, y: top, width: app.frame.width, height: max(1, bottom - top))
    }

    /// On the screen as a whole, and no part of it under a bar. What stands in a bar itself is free. For an element that hangs over the edge
    /// of the screen, `tap` of XCTest moves the page by itself, and not always to the right place.
    private func isFree(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable, app.frame.contains(element.frame) else { return false }
        for bar in [app.tabBars.firstMatch, app.navigationBars.firstMatch] where bar.exists && bar.isHittable && bar.frame.intersects(element.frame) {
            if !bar.descendants(matching: .any).matching(identifier: element.identifier).firstMatch.exists { return false }
        }
        return true
    }

    /// Where to tap an element that is on the screen but too large, or too near a bar, to be free as a whole.
    private func freeSpot(of element: XCUIElement) -> CGPoint? {
        guard element.exists else { return nil }
        let frame = element.frame, seen = frame.intersection(free)
        guard !seen.isNull, seen.height >= min(44, frame.height), seen.width > 0 else { return nil }
        return CGPoint(x: seen.midX, y: seen.midY)
    }

    private func point(_ spot: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.x - app.frame.minX, dy: spot.y - app.frame.minY))
    }

    /// Moves the page by a little more than half of what is free, or less on a large screen, where a finger beside a sheet would close it.
    /// A swipe would throw the page, and jump over things on a low screen.
    func scroll(down: Bool) {
        if app.navigationBars["Settings"].exists { // a sheet that stands free on a large screen, and closes when it is dragged down
            print("\nTREE swipe \(down ? "up" : "down") in the sheet")
            return down ? app.swipeUp(velocity: .slow) : app.swipeDown(velocity: .slow)
        }
        let free = free, way = min(190, 0.3 * free.height), low = CGPoint(x: free.midX, y: free.midY + way), high = CGPoint(x: free.midX, y: free.midY - way)
        point(down ? low : high).press(forDuration: 0.05, thenDragTo: point(down ? high : low), withVelocity: .default, thenHoldForDuration: 0.1)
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
            // a written answer is marked at once; the button to give up fades out then, and must not be tapped any more
            var isMarked = false
            if element("writing").exists {
                element("writing").typeText("word\n")
                isMarked = element("verdict").waitForExistence(timeout: 5)
            }
            if !isMarked, giveUp.exists {
                for _ in 0..<6 where !giveUp.isHittable { app.swipeUp() }
                giveUp.tap()
            }
        }
        see("verdict")
        tap("next")
        let isGone = element("verdict").waitForNonExistence(timeout: 10)
        if !isGone { explain("the answered question") }
        XCTAssertTrue(isGone, "the answered question stays on the screen")
        return isGone
    }

    func shot(_ name: String) {
        // the picture of the app is cut off when the device lies on its side; the one of the screen is whole
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
    }
}
