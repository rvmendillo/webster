import Foundation
import Observation

/// The Progress tab.
@Observable @MainActor
public final class ProgressModel {
    /// The words that start with one letter.
    public struct Letter: Equatable, Sendable, Identifiable {
        public let id: String
        public let words: Int
        /// Off the study list: known, assumed known, or mastered.
        public let done: Int
        public var share: Double { Double(done) / Double(max(1, words)) }
    }

    public struct SkillScore: Equatable, Sendable, Identifiable {
        public let kind: Kind
        public let score: Learner.Score
        public var id: Int { kind.rawValue }
    }

    /// When the list would be finished with another number of minutes a day.
    public struct Pace: Equatable, Sendable, Identifiable {
        public let minutes: Int
        public let forecast: Forecast
        public var id: Int { minutes }
    }

    public struct Page: Equatable, Sendable {
        public let known: Estimate
        /// The level from 0 to 100, over the whole dictionary.
        public let grade: Int
        /// Families that were asked about, and those that right answers proved.
        public let tested: Int, proven: Int
        /// Nil until a test said something about the level.
        public let comparison: Comparison?
        public let letters: [Letter]
        public let subjects: [Subject]
        public let scores: [SkillScore]
        public let paces: [Pace]
        public let mastered: Int, learning: Int
        public let streak: Int, days: Int, answers: Int
    }

    public private(set) var page: Page?
    @ObservationIgnored private let app: AppModel

    public init(app: AppModel) { self.app = app }

    /// One point for each day of use, the last one for now.
    public var days: [DayNote] {
        let note = app.learner.note(app.now)
        return app.days.filter { $0.day != note.day } + (app.learner.level.answers > 0 ? [note] : [])
    }

    public var results: [TestResult] { app.results }
    public var minutes: Int { app.settings.minutes }

    public func update() async {
        let (learner, bank, now) = (app.learner, app.bank, app.now)
        page = await Task.detached { learner.progress(bank, now) }.value
    }
}

extension Learner {
    func progress(_ bank: WordBank, _ now: Date) -> ProgressModel.Page {
        var words: [String: Int] = [:], done: [String: Int] = [:]
        for id in lexicon.ids where isStudied(id) {
            let letter = lexicon.letter(of: id)
            words[letter, default: 0] += 1
            if status(of: id).isDone { done[letter, default: 0] += 1 }
        }
        let note = note(now), choices = Set(Settings.minuteChoices.filter { $0 >= 10 } + [settings.minutes]).sorted()
        return ProgressModel.Page(
            known: known(now), grade: grade(now), tested: testedFamilies, proven: provenFamilies, comparison: comparison(),
            letters: words.keys.sorted().map { .init(id: $0, words: words[$0] ?? 0, done: done[$0] ?? 0) },
            subjects: subjects(bank),
            scores: Kind.allCases.compactMap { kind in scores[kind].map { .init(kind: kind, score: $0) } },
            paces: choices.map { .init(minutes: $0, forecast: forecast(now, minutes: $0)) },
            mastered: note.mastered, learning: note.learning, streak: streak(now), days: days.count, answers: days.values.reduce(0, +)
        )
    }
}
