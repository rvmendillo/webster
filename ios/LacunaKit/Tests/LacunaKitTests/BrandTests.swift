import XCTest
@testable import LacunaKit

/// Colours that can be read, and words and numbers as the app writes them.
final class BrandTests: XCTestCase {
    func testTextCanBeReadOnItsBackground() {
        for (text, background) in Palette.textOnBackground {
            for (look, colour) in [("light", Palette.light), ("dark", Palette.dark)] {
                XCTAssertGreaterThanOrEqual(colour(text).contrast(with: colour(background)), 4.5, "\(text) on \(background), \(look)")
            }
        }
        let black = Palette.Colour(0), white = Palette.Colour(0xFFFFFF)
        XCTAssertEqual(black.contrast(with: white), 21, accuracy: 0.01)
        XCTAssertEqual(white.contrast(with: white), 1)
        XCTAssertEqual(Palette.Colour(0xFF8000).green, 128.0 / 255, accuracy: 1e-9)
        for role in Palette.Role.allCases { XCTAssertTrue(Palette.light(role).hex <= 0xFFFFFF && Palette.dark(role).hex <= 0xFFFFFF) }
    }

    func testNumbersAndCounts() {
        XCTAssertEqual(number(31_400), "31,400")
        XCTAssertEqual([count(1, "word"), count(2, "word"), count(1200, "family"), count(1, "family"), count(3, "day")], ["1 word", "2 words", "1,200 families", "1 family", "3 days"])
        XCTAssertEqual([percent(0), percent(0.001), percent(0.543), percent(0.999), percent(1)], ["0%", "less than 1%", "54%", "more than 99%", "100%"])
        XCTAssertEqual([about(31_412), about(412), about(41.4), about(999.6)], [31_400, 410, 41, 1000])
    }

    func testTheSixteenTestsAndTheGame() {
        XCTAssertEqual(Test.allCases.count, 17)
        XCTAssertEqual(Test.Group.allCases.map { $0.tests.count }, [4, 8, 4, 1])
        XCTAssertEqual(Set(Test.allCases.compactMap(\.kind)).count, 12)
        for test in Test.allCases {
            XCTAssertFalse(test.title.isEmpty || test.summary.isEmpty || test.length.isEmpty || test.lengths.isEmpty || test.id.isEmpty)
        }
        for group in Test.Group.allCases { XCTAssertFalse(group.title.isEmpty || group.id.isEmpty) }
    }
}
