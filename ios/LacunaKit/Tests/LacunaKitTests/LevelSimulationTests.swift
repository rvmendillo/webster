import XCTest
@testable import LacunaKit

/// The claims about the Level test, checked on 1,000 made-up people. They do not follow the app's own model:
/// the difficulty of every word is off by a random amount, people differ by subject, and some say "I know it" too often.
final class LevelSimulationTests: XCTestCase {
    struct Person: Sendable {
        let ability: Double, slope: Double
        let offsets: [Double]
        /// How often they claim real words they do not know, and made-up words.
        let claims: Double, madeUp: Double
        /// Only loosely follows how common words are.
        let isLoose: Bool

        func chance(_ difficulty: Double, _ field: Int, noise: Double) -> Double { logistic(slope * (ability + offsets[field] - difficulty - noise * (isLoose ? 1.6 : 1))) }
    }

    struct Outcome: Sendable {
        let truth: Double, known: Double, low: Double, high: Double
        let asked: Int
        let assumed: Double, assumedWrong: Double
        let careless: Bool
    }

    static func gaussian(_ random: inout SeededGenerator) -> Double {
        (-2 * log(Double.random(in: 1e-12..<1, using: &random))).squareRoot() * cos(2 * .pi * Double.random(in: 0..<1, using: &random))
    }

    static func person(_ n: Int, _ random: inout SeededGenerator) -> Person {
        let fields = Words.lexicon.fields.count
        var offsets = (0..<fields).map { _ in 0.45 * gaussian(&random) }
        if n % 5 == 0 { offsets[Int.random(in: 0..<fields, using: &random)] += 2 } // a specialist
        let careless = n % 4 == 0
        let claims = careless ? Double.random(in: 0.12...0.4, using: &random) : Double.random(in: 0...0.08, using: &random)
        let loose = n % 7 == 0
        return Person(ability: Double.random(in: -7.0...4.0, using: &random), slope: exp(0.22 * gaussian(&random)) * (loose ? 0.75 : 1), offsets: offsets,
                      claims: claims, madeUp: claims * Double.random(in: 0.6...1.1, using: &random), isLoose: loose)
    }

    /// How far the real difficulty of each word is from the predicted one. The same for everybody.
    static let noise: [Double] = {
        var random = SeededGenerator(seed: 99)
        return (0...Words.lexicon.count).map { _ in 0.6 * gaussian(&random) }
    }()
    static let sample: [WordID] = {
        var random = SeededGenerator(seed: 4)
        return WordPicker(Words.lexicon, offensive: true).sample(3000, &random)
    }()

    static func take(_ n: Int, _ length: LevelTest.Length) -> Outcome {
        var random = SeededGenerator(seed: UInt64(n) &* 7919 &+ 13)
        let person = person(n, &random), lexicon = Words.lexicon
        func chance(_ id: WordID) -> Double { person.chance(lexicon.difficulty(id), lexicon.field(id), noise: noise[id]) }
        func happens(_ chance: Double) -> Bool { Double.random(in: 0..<1, using: &random) < chance }
        var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, kind: { _, kinds in kinds[0] }, sentence: Words.maker.sentence, seed: UInt64(n)), said: [WordID: Bool] = [:]
        while let step = test.step {
            switch step {
            case .page(let entries):
                test.answer(known: Set(entries.indices.filter { i in
                    guard let id = entries[i].word else { return happens(person.madeUp) }
                    let known = happens(chance(id))
                    said[id] = known
                    return happens(known ? 0.97 : person.claims)
                }))
            case .question(let id, _): test.answer(right: happens(said[id] ?? happens(chance(id)) ? 0.96 : 0.35))
            }
        }
        let level = test.model.level(), asked = test.pagesDone * length.size + test.asked + test.checks.asked
        var truth = 0.0, assumed = 0.0, wrong = 0.0
        for id in sample {
            let p = chance(id)
            truth += p
            if level.chance(of: id, in: lexicon) >= AssumedThreshold.steps[0] {
                assumed += 1
                wrong += 1 - p
            }
        }
        return Outcome(truth: truth / Double(sample.count), known: level.known / Double(level.total), low: level.low / Double(level.total), high: level.high / Double(level.total),
                       asked: asked, assumed: assumed, assumedWrong: wrong, careless: person.claims > 0.1)
    }

    func testAThousandLearnersTakeTheQuickTest() { check(.short) }

    /// Fewer words, but some have to be shown to be known.
    func testAThousandLearnersTakeTheTestInSentences() { check(.sentences) }

    /// Real questions keep the same promises.
    func testAThousandLearnersTakeTheCompleteTest() { check(.full) }

    /// Twice the questions, a narrower range.
    func testAThousandLearnersTakeTheDeepTest() { check(.deep, halfRange: 0.055) }

    private func check(_ length: LevelTest.Length, halfRange: Double = 0.075) {
        _ = (Self.noise, Self.sample, Words.picker, Words.bank)
        let outcomes = inParallel(1000) { Self.take($0, length) }
        func median(_ xs: [Double]) -> Double { xs.sorted()[xs.count / 2] }
        let errors = outcomes.map { abs($0.known - $0.truth) }
        let inside = Double(outcomes.count { $0.low <= $0.truth && $0.truth <= $0.high }) / Double(outcomes.count)
        let wrong = outcomes.reduce(0) { $0 + $1.assumedWrong } / outcomes.reduce(0) { $0 + $1.assumed }
        let careless = outcomes.filter(\.careless)
        let bias = outcomes.reduce(0) { $0 + $1.known - $1.truth } / Double(outcomes.count)
        print("SIMULATION", length.rawValue, String(format: "median error %.4f, 90th percentile %.4f, bias %+.4f, over-claimers %.4f, range holds truth %.3f, half range %.4f, questions %.1f, assumed wrong %.4f, share assumed %.3f",
                     median(errors), errors.sorted()[900], bias, median(careless.map { abs($0.known - $0.truth) }), inside, median(outcomes.map { ($0.high - $0.low) / 2 }),
                     Double(outcomes.reduce(0) { $0 + $1.asked }) / 1000, wrong, outcomes.reduce(0) { $0 + $1.assumed } / Double(Self.sample.count * 1000)))
        XCTAssertLessThanOrEqual(median(errors), 0.03)
        XCTAssertLessThanOrEqual(median(outcomes.map { ($0.high - $0.low) / 2 }), halfRange)
        XCTAssertGreaterThanOrEqual(inside, 0.85)
        XCTAssertLessThanOrEqual(wrong, 0.05)
    }
}
