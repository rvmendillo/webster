import Foundation
import Observation

/// A test of questions, from the choice of words to the result. The Level test and Quick Sort have models of their own.
@Observable @MainActor
public final class TestModel {
    /// Which words are asked.
    public enum Words: String, CaseIterable, Identifiable, Sendable {
        case level, gaps, learning, all

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .level: "Around my level"
            case .gaps: "Next on my list"
            case .learning: "Words I am learning"
            case .all: "The whole dictionary"
            }
        }
    }

    public enum Screen {
        case setup
        case preparing
        case question(QuestionModel)
        case result(Outcome)
        /// There is nothing to ask, and why.
        case nothing(String)
    }

    public struct Outcome: Equatable, Sendable {
        public let right: Int, asked: Int
        public let missed: [WordID]
        public let seconds: Double
        /// What the result says about more than these questions.
        public let conclusion: String?
        public var share: Double { Double(right) / Double(max(1, asked)) }
    }

    public let test: Test
    public var words = Words.level
    public var length: Int
    /// The subject of a Field test.
    public var field: Int?
    public private(set) var screen = Screen.setup
    /// The place of the question on the screen, from 1.
    public private(set) var number = 0
    public private(set) var count = 0
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var waiting: [Question] = []
    @ObservationIgnored private var outcomes: [QuestionModel.Outcome] = []
    @ObservationIgnored private var wrong = 0

    public init(_ test: Test, app: AppModel) {
        self.test = test
        self.app = app
        length = test.lengths[0]
    }

    /// Subjects with enough words for a Field test, and the share of their words that the user knows.
    public func subjects() -> [Subject] { app.learner.subjects(app.bank) }

    /// Makes the questions away from the main thread, and shows the first.
    public func start() async {
        screen = .preparing
        let (maker, learner, seed) = (app.maker, app.learner, app.services.seed()), (test, words, length, field) = (test, words, length, field)
        waiting = await Task.detached { Self.questions(test, words: words, count: length, field: field, maker: maker, learner: learner, seed: seed) }.value
        count = waiting.count
        next()
    }

    /// Goes to the next question, or to the result.
    public func next() {
        guard number < waiting.count else {
            finish()
            return
        }
        let question = waiting[number]
        number += 1
        screen = .question(QuestionModel(question, now: app.services.now) { [weak self] in self?.record($0, of: question.kind) })
    }

    private func record(_ found: [QuestionModel.Outcome], of kind: Kind) {
        let place: Answer.Place = switch test {
        case .audit: .audit
        case .field: .fieldTest
        default: .practice
        }
        if case .question(let model) = screen, model.chosen != nil, found.contains(where: { !$0.isRight }) { wrong += 1 }
        for outcome in found {
            // a gap may hold a word of a family whose head is the one that is studied
            let word = app.lexicon.text(app.learner.studied(for: outcome.word))
            app.add(Answer(word: word, kind: kind, isRight: outcome.isRight, wasHard: outcome.wasHard, seconds: outcome.seconds, date: app.now, place: place))
        }
        outcomes += found
    }

    private func finish() {
        guard !outcomes.isEmpty else {
            screen = .nothing(words == .learning ? "None of the words you are learning can be asked this way yet. Choose other words." : "There is no word to ask this way.")
            return
        }
        let right = outcomes.count { $0.isRight }, seconds = outcomes.reduce(0) { $0 + $1.seconds }, missed = outcomes.filter { !$0.isRight }.map { app.learner.studied(for: $0.word) }
        var name = test.rawValue, low: Double?, high: Double?, conclusion: String?
        if test == .audit {
            let score = Audit.score(right: right, wrong: wrong, asked: outcomes.count)
            (low, high) = (score.low, score.high)
            conclusion = "You know about \(percent(score.share)) of the words in the dictionary. The true number is probably between \(percent(score.low)) and \(percent(score.high))."
        } else if let field {
            let subject = app.lexicon.fields[field]
            name += ":" + subject
            conclusion = "You know about \(percent(app.learner.level.share(ofField: field, in: app.bank))) of the words about \(subject.lowercased())."
        }
        app.add(TestResult(test: name, date: app.now, seconds: seconds, right: right, asked: outcomes.count, low: low, high: high, missed: missed.map(app.lexicon.text)))
        screen = .result(Outcome(right: right, asked: outcomes.count, missed: missed, seconds: seconds, conclusion: conclusion))
    }

    /// The questions of a test. A word that has no question of the wanted kind makes room for another.
    nonisolated static func questions(_ test: Test, words: Words, count: Int, field: Int?, maker: QuestionMaker, learner: Learner, seed: UInt64) -> [Question] {
        var random = SeededGenerator(seed: seed)
        let lexicon = learner.lexicon, settings = learner.settings
        var out: [Question] = [], used = Set<WordID>()
        func add(_ id: WordID, _ kinds: [Kind]) {
            if used.insert(id).inserted, let question = maker.make(anyOf: kinds, for: id, &random) { out.append(question) }
        }
        switch test {
        case .audit:
            let picker = WordPicker(lexicon, offensive: settings.includesOffensive)
            // no word is excluded, or the sample would not stand for the whole
            for id in picker.sample(count * 2, &random) where out.count < count { add(id, [.meaning, .reverse, .recall]) }
        case .field:
            let picker = WordPicker(lexicon, tiers: settings.tiers, field: field, offensive: settings.includesOffensive)
            // words that were asked before say little new about the level
            let ids = FieldTest.words(level: learner.level, picker: picker, excluding: Set(learner.records.keys), canAsk: { lexicon.giveaway($0) == .none }, seed: seed)
            for id in ids where out.count < count { add(id, [.meaning, .reverse].shuffled(using: &random)) }
        case .passage:
            let numbers = switch words {
            case .level: lexicon.passages(near: learner.level.ability, limit: 200)
            case .gaps: learner.gaps().prefix(500).flatMap(lexicon.passages(with:))
            case .learning: learner.cards.keys.sorted().flatMap(lexicon.passages(with:))
            case .all: lexicon.passages(near: 0, limit: .max)
            }
            var seen = Set<Int>()
            for number in numbers.shuffled(using: &random) where out.count < count && seen.insert(number).inserted {
                if let question = maker.passage(number, &random) { out.append(question) }
            }
        default:
            guard let kind = test.kind else { return [] }
            if words == .learning || words == .gaps {
                let list = words == .gaps ? learner.gaps() : learner.cards.keys.sorted().shuffled(using: &random)
                for id in list where out.count < count && !learner.skipped.contains(id) { add(id, [kind]) }
                return out
            }
            let picker = WordPicker(lexicon, tiers: settings.tiers, offensive: settings.includesOffensive)
            for attempt in 0..<count * 200 where out.count < count {
                let near = learner.level.ability + Double.random(in: -1.5...1.5, using: &random)
                // words that were never asked come first, so that in time every word is
                let isFree = { (id: WordID) in !used.contains(id) && (attempt >= count * 100 || learner.records[id] == nil) }
                let id = words == .all ? picker.sample(1, &random, where: isFree).first : picker.word(near: near, &random, where: isFree)
                if let id { add(id, [kind]) }
            }
        }
        return out
    }
}

/// A subject such as "Food and drink".
public struct Subject: Equatable, Sendable, Identifiable {
    public let id: Int
    public let name: String
    /// Words of this subject that can be asked.
    public let words: Int
    /// The share of its words that the user knows.
    public let share: Double
}

extension Learner {
    static let fewestWordsOfSubject = 150

    /// Subjects with enough words for a test, from A to Z.
    public func subjects(_ bank: WordBank) -> [Subject] {
        var counts = Array(repeating: 0, count: lexicon.fields.count)
        for id in lexicon.ids where lexicon.isHead(id) && lexicon.hasKnownField(id) { counts[lexicon.field(id)] += 1 }
        return counts.indices.filter { counts[$0] >= Self.fewestWordsOfSubject }
            .map { Subject(id: $0, name: lexicon.fields[$0], words: counts[$0], share: level.share(ofField: $0, in: bank)) }.sorted { $0.name < $1.name }
    }
}
