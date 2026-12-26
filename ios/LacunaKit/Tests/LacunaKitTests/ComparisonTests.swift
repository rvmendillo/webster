import XCTest
@testable import LacunaKit

/// The section "How this compares".
final class ComparisonTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }

    /// Someone who knows the words up to this difficulty.
    private func comparison(_ limit: Double) -> Comparison {
        var model = LevelModel(bank: Words.bank)
        for difficulty in stride(from: limit - 4, through: limit + 4, by: 0.1) { model.add(.question(difficulty: difficulty, field: 0, right: difficulty < limit, luck: 0.3, claimed: false)) }
        return Comparison(model.level(), lexicon: lexicon)
    }

    func testWordsGetHarderFromA1ToC2() {
        let graded = Dictionary(grouping: lexicon.ids.filter { lexicon.cefr($0) != nil }) { lexicon.cefr($0)! }
        XCTAssertEqual(Set(graded.keys), Set(CEFR.allCases))
        let means = CEFR.allCases.map { level in graded[level]!.map(lexicon.difficulty).reduce(0, +) / Double(graded[level]!.count) }
        XCTAssertEqual(means, means.sorted())
        XCTAssertEqual(lexicon.cefr(Words.id("house")), .a1)
        XCTAssertNil(lexicon.cefr(Words.id("obdurate")))
        XCTAssertEqual(CEFR.allCases.map(\.label), ["A1", "A2", "B1", "B2", "C1", "C2"])
        XCTAssertLessThan(CEFR.b2, .c1)
        XCTAssertEqual(CEFR.b2.id, 4)
    }

    func testALearnerAndANativeSpeaker() throws {
        let beginner = comparison(-7.5), learner = comparison(-5), native = comparison(-0.7), reader = comparison(2)
        XCTAssertLessThanOrEqual(beginner.level, .a2)
        XCTAssertGreaterThan(learner.level, beginner.level)
        XCTAssertEqual(native.level, .c2)
        XCTAssertEqual(reader.level, .c2)
        XCTAssertGreaterThan(native.common, 4800)
        // the levels are learned in their order
        for one in [beginner, learner, native] { XCTAssertEqual(one.steps.map(\.share), one.steps.map(\.share).sorted(by: >)) }
        XCTAssertEqual(native.steps.map(\.id), [1, 2, 3, 4, 5, 6])
        // someone in the middle of the scale of 20-year-olds is near the middle of them
        let young = try XCTUnwrap(native.natives.first { $0.exam.name.hasPrefix("20") }), old = try XCTUnwrap(native.natives.first { $0.exam.name.hasPrefix("60") })
        XCTAssertEqual(Double(young.below), 50, accuracy: 18)
        XCTAssertLessThan(old.below, young.below, "older people know more words")
        XCTAssertTrue(young.low <= young.below && young.below <= young.high)
        XCTAssertGreaterThan(reader.natives[0].below, 90)
        XCTAssertLessThan(learner.natives[0].below, 5)
        XCTAssertEqual(young.id, young.exam.id)
    }

    func testExamsOfManyCountries() throws {
        let exams = lexicon.exams()
        XCTAssertGreaterThanOrEqual(Set(exams.map(\.country)).count, 8)
        for exam in exams {
            XCTAssertTrue(exam.source.hasPrefix("https://"), exam.name)
            XCTAssertFalse(exam.note.isEmpty || exam.country.isEmpty)
        }
        let native = comparison(-0.7), beginner = comparison(-7.5)
        XCTAssertTrue(native.exams.allSatisfy(\.isReached))
        XCTAssertFalse(beginner.exams.contains(where: \.isReached))
        let gaokao = try XCTUnwrap(native.exams.first { $0.exam.name.hasPrefix("Gaokao") }), eiken = try XCTUnwrap(native.exams.first { $0.exam.name == "Eiken Grade 1" })
        XCTAssertEqual(gaokao.exam.measure, .words(3000))
        XCTAssertGreaterThan(gaokao.share ?? 0, 0.95)
        XCTAssertTrue(gaokao.wording.contains("of the 3,000 most common words"), gaokao.wording)
        XCTAssertEqual(eiken.exam.measure, .level(.c1))
        XCTAssertNil(eiken.share)
        XCTAssertEqual(eiken.wording, "Level C1.")
        XCTAssertEqual(eiken.id, eiken.exam.id)
        XCTAssertTrue(native.headline.contains("level C2"), native.headline)
        XCTAssertTrue(native.natives[0].wording.hasPrefix("You know more words than about "))
        XCTAssertFalse(Comparison.limits.isEmpty)
        let odd = Comparison.Row(exam: native.natives[0].exam, isReached: true, share: nil)
        XCTAssertEqual(odd.wording, "")
    }

    func testPercentiles() {
        func place(_ x: Double) -> Int { Comparison.percentile(x, low: 100, middle: 200, high: 400) }
        XCTAssertEqual([place(100), place(200), place(400), place(-9999), place(9999)], [5, 50, 95, 1, 99])
        XCTAssertEqual(Comparison.Natives(exam: lexicon.exams()[0], below: 99, low: 99, high: 99).wording, "You know more words than about 99 of 100.")
    }

    func testThereIsNothingToCompareWithoutAnswers() {
        XCTAssertNil(makeLearner().comparison())
        XCTAssertNotNil(makeLearner([answer("obdurate", .meaning, true, day(0))]).comparison())
    }
}
