import Foundation
import Observation

/// Pairs: six words and six meanings, against the clock. It is a game. Its answers do not count for the level, because the last pairs can be
/// found by leaving out the others. It uses words that are learned or known already: a meaning that is seen here would spoil the check of a
/// word that is still to be asked.
@Observable @MainActor
public final class PairsModel {
    nonisolated public static let size = 6

    public struct Card: Equatable, Sendable, Identifiable {
        public let id: Int
        public let word: WordID
        public let text: String
        public let isWord: Bool
    }

    public enum Screen: Equatable { case preparing, playing, nothing, result(Outcome) }

    public struct Outcome: Equatable, Sendable {
        public let seconds: Double
        public let misses: Int
        /// The words that were in a wrong pair.
        public let missed: [WordID]
        /// The fastest game before this one.
        public let best: Double?
        public var isBest: Bool { best.map { seconds < $0 } ?? true }
    }

    public private(set) var screen = Screen.preparing
    /// Words on one side and meanings on the other, each in an order of its own.
    public private(set) var words: [Card] = []
    public private(set) var meanings: [Card] = []
    public private(set) var chosen: Card?
    /// Words whose pair was found.
    public private(set) var found: Set<WordID> = []
    /// Goes up with every wrong pair, and the two cards of the last one.
    public private(set) var misses = 0
    public private(set) var wrong: Set<Int> = []
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var missed: [WordID] = []
    @ObservationIgnored private var began = Date.distantPast

    public init(app: AppModel) { self.app = app }

    /// Asks for another game. The screen starts it when it shows that it is shuffling.
    public func again() { screen = .preparing }

    public func start() async {
        let (learner, maker, seed) = (app.learner, app.maker, app.services.seed())
        let pairs = await Task.detached { Self.pairs(learner, maker, seed: seed) }.value
        (chosen, found, misses, wrong, missed) = (nil, [], 0, [], [])
        guard pairs.count == Self.size else {
            screen = .nothing
            return
        }
        var random = SeededGenerator(seed: seed)
        let cards = pairs.enumerated().map { place, pair in
            (Card(id: place, word: pair.word, text: app.lexicon.text(pair.word), isWord: true), Card(id: place + Self.size, word: pair.word, text: pair.meaning, isWord: false))
        }
        (words, meanings) = (cards.map(\.0).shuffled(using: &random), cards.map(\.1).shuffled(using: &random))
        (screen, began) = (.playing, app.now)
    }

    /// Chooses a card, or tries it with the one that is chosen.
    public func tap(_ card: Card) {
        guard screen == .playing, !found.contains(card.word) else { return }
        wrong = []
        guard let first = chosen, first.isWord != card.isWord else {
            chosen = chosen == card ? nil : card
            return
        }
        pair(first, card)
    }

    /// Tries two cards together, whatever was chosen before.
    public func pair(_ first: Card, _ card: Card) {
        guard screen == .playing, first.isWord != card.isWord, !found.contains(first.word), !found.contains(card.word) else { return }
        (chosen, wrong) = (nil, [])
        guard first.word == card.word else {
            misses += 1
            wrong = [first.id, card.id]
            for word in [first.word, card.word] where !missed.contains(word) { missed.append(word) }
            return
        }
        found.insert(card.word)
        if found.count == Self.size { finish() }
    }

    private func finish() {
        let seconds = max(0, app.now.timeIntervalSince(began)), best = app.bestPairs
        app.add(TestResult(test: Test.pairs.rawValue, date: app.now, seconds: seconds, right: max(0, Self.size - missed.count), asked: Self.size, missed: missed.map(app.lexicon.text)))
        screen = .result(Outcome(seconds: seconds, misses: misses, missed: missed, best: best))
    }

    /// Words that are being learned or are known, whose meanings cannot be taken for one another. Only someone without a level gets others.
    nonisolated static func pairs(_ learner: Learner, _ maker: QuestionMaker, seed: UInt64) -> [(word: WordID, meaning: String)] {
        var random = SeededGenerator(seed: seed), out: [(word: WordID, meaning: String)] = [], used = Set<WordID>()
        let picker = WordPicker(learner.lexicon, tiers: learner.settings.tiers, offensive: learner.settings.includesOffensive)
        let learning = learner.cards.keys.filter { !learner.skipped.contains($0) }.sorted().shuffled(using: &random).prefix(size / 2)
        for attempt in 0..<400 where out.count < size {
            let near = learner.level.ability + Double.random(in: -5 ... -1.5, using: &random)
            let next = attempt < learning.count ? learning[attempt] : picker.word(near: near, &random, where: { !used.contains($0) })
            guard let id = next, used.insert(id).inserted, learner.cards[id] != nil || learner.level.answers == 0 || learner.status(of: id).isDone && !learner.skipped.contains(id), let meaning = maker.clue(id), !out.contains(where: { maker.areClose($0.word, id) || $0.meaning == meaning }) else { continue }
            out.append((id, meaning))
        }
        return out
    }
}

extension AppModel {
    /// The fastest game of Pairs, in seconds.
    public var bestPairs: Double? { results.filter { $0.kindOfTest == .pairs }.map(\.seconds).min() }
}
