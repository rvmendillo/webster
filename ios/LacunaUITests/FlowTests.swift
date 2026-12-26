import XCTest

/// Everything a user does, from the first start to a restored backup.
final class FlowTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testFirstStartToTheGaps() {
        let d = Driver(self)
        d.launch("-fresh")
        for _ in 0..<4 { d.tap("next") }
        d.tap("start")
        for _ in 0..<2 {
            d.see("word-0", 40)
            for word in 0..<6 { d.tap("word-\(word)") }
            d.tap("next")
        }
        XCTAssertTrue(d.answer(), "the first question")
        d.see("live-level")
        d.shot("level-question")
        for _ in 0..<75 where !d.element("level-result").exists { d.answer() }
        d.see("level-result", 40)
        d.see("cefr")
        d.shot("level-result")
        d.tap("done")
        XCTAssertEqual(d.see("main-button", 40).label, "Start")
    }

    @MainActor
    func testASessionThatIsLeftAndFinished() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.tap("main-button")
        XCTAssertTrue(d.answer(), "the first question")
        d.app.terminate()
        // closed in the middle: it goes on where it stopped
        d.launch()
        XCTAssertEqual(d.see("main-button", 40).label, "Continue")
        d.tap("main-button")
        // right answers, because every wrong one adds a lesson and another question
        for _ in 0..<120 {
            if d.isAsking { d.answer(right: true) } else if d.element("summary").exists { break } else if d.element("next").exists { d.tap("next") }
        }
        d.see("summary")
        d.shot("summary")
        d.tap("done")
        d.see("plan")
    }

    /// The Level test In sentences, from its choice to its result.
    @MainActor
    func testTheLevelTestInSentences() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.tab("Tests")
        d.tap("test-level")
        d.tap("length-sentences")
        d.tap("start")
        for page in 0..<9 {
            d.see("sentence-0", 40)
            d.tap("sentence-\(page % 3)") // the lower ones can be behind the button
            if page == 0 { d.shot("level-sentences") }
            d.tap("next")
        }
        for _ in 0..<10 { XCTAssertTrue(d.answer(right: true), "a question about a word that was said to be known") }
        d.see("level-result", 40)
        d.see("comprehension")
        d.shot("level-sentences-result")
        d.tap("done")
        d.see("test-level")
    }

    @MainActor
    func testEveryTest() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.tab("Tests")
        for test in ["meaning", "reverse", "synonym", "opposite", "oddOneOut", "wordParts", "recall", "dictation", "fillTheGap", "whichMeaning", "rightUse", "passage", "field", "audit"] {
            d.tap("test-\(test)")
            if test == "field" {
                let subject = d.app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'food' OR label CONTAINS[c] 'plant'")).firstMatch
                XCTAssertTrue(subject.waitForExistence(timeout: 30), "a subject")
                subject.tap()
            }
            d.tap("start")
            XCTAssertTrue(d.answer(), test)
            if test == "meaning" { // one test to its end
                for _ in 0..<20 where !d.element("score").exists { d.answer() }
                d.see("score")
                d.shot("result")
                d.tap("done")
            } else {
                d.tap("close")
                if d.app.buttons["Leave"].firstMatch.waitForExistence(timeout: 4) { d.app.buttons["Leave"].firstMatch.tap() } else if d.element("done").exists { d.element("done").tap() }
            }
            XCTAssertTrue(d.element("test-meaning").waitForExistence(timeout: 20) || d.element("test-\(test)").exists, "back after \(test)")
        }
    }

    @MainActor
    func testQuickSort() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.tab("Tests")
        d.tap("test-quickSort")
        for round in 0..<4 { d.tap(round % 2 == 0 ? "known" : "unknown") }
        d.tap("undo")
        d.tap("known")
        d.tap("close")
        d.see("test-quickSort")
    }

    @MainActor
    func testPairsAndTheWordOfTheDay() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        d.tap("uncover")
        d.see("day-meaning")
        d.shot("word-of-the-day")
        d.tab("Tests")
        d.tap("test-pairs")
        d.see("pair-word-0", 40)
        d.shot("pairs")
        d.tap("pair-word-0")
        d.tap("pair-meaning-1") // a wrong pair first
        for pair in 0..<6 {
            d.tap("pair-word-\(pair)")
            d.tap("pair-meaning-\(pair)")
        }
        d.see("score")
        d.shot("pairs-result")
        d.tap("done")
        // a word card is thrown to the right
        d.tap("test-quickSort")
        // on its side a phone has little room, and the buttons must still be there
        XCUIDevice.shared.orientation = .landscapeLeft
        d.tap("unknown")
        XCUIDevice.shared.orientation = .portrait
        let card = d.see("headword", 40), before = card.label
        card.swipeRight(velocity: .fast)
        let next = expectation(for: NSPredicate(format: "label != %@", before), evaluatedWith: d.element("headword"))
        wait(for: [next], timeout: 10)
        d.shot("quick-sort")
        d.tap("close")
    }

    @MainActor
    func testSearchAndTheOfficialEntry() {
        let d = Driver(self)
        d.launch("-fresh", "-learner", "-key")
        d.tab("Words")
        let search = d.app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 20), "the search field")
        search.tap()
        search.typeText("ran")
        d.tap("row-run")
        d.see("headword")
        d.shot("word")
        d.tap("mw-look-up")
        d.see("mw-entry")
        d.shot("official")
    }

    @MainActor
    func testBackupEraseRestore() {
        let d = Driver(self)
        d.launch("-fresh", "-learner")
        XCTAssertEqual(d.see("main-button", 40).label, "Start")
        d.tap("settings")
        d.tap("backup")
        d.tap("erase")
        d.tap("erase-everything")
        d.tap("erase-for-good")
        // without progress the app starts from the beginning
        d.see("next", 40)
        for _ in 0..<4 { d.tap("next") }
        d.tap("later")
        XCTAssertEqual(d.see("main-button", 40).label, "Take the Level test")
        d.tap("settings")
        d.tap("restore")
        d.tap("replace")
        d.tap("done")
        XCTAssertEqual(d.see("main-button", 40).label, "Start")
    }
}
