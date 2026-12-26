import Foundation

/// One word a day that the user probably does not know yet, to guess and to open. It stays all day, unless it was studied or left the list.
public struct WordOfTheDay: Equatable, Sendable {
    public let word: WordID
    public let meaning: String
    /// What the user said about it today. Nil while it is still to be guessed.
    public let claim: Bool?

    /// The word that was chosen for a day, saved because every answer moves the gaps it was chosen from.
    public struct Choice: Codable, Equatable, Sendable {
        public let day: Date
        /// By its spelling, like an answer.
        public let word: String
        /// The questions about it before that day's choice. One more, and the word was studied since.
        public let asked: Int
    }
}

extension Learner {
    /// Questions that were answered about a word.
    func asked(_ id: WordID) -> Int { records[id].map { $0.right + $0.wrong } ?? 0 }

    /// The word chosen earlier today, or else one from the most useful gaps, another one each day.
    func wordOfTheDay(_ gaps: [WordID], _ now: Date, chosen: WordOfTheDay.Choice? = nil) -> WordOfTheDay? {
        let maker = QuestionMaker(lexicon)
        func isToday(_ id: WordID) -> Bool { records[id]?.last.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
        // what was said about it may take it off the list of gaps, but not off the screen
        if let chosen, calendar.isDate(chosen.day, inSameDayAs: now), let id = lexicon.words(spelled: chosen.word).first(where: { lexicon.text($0) == chosen.word }),
           isStudied(id), !skipped.contains(id), cards[id] == nil, asked(id) == chosen.asked, let meaning = maker.clue(id) {
            return WordOfTheDay(word: id, meaning: meaning, claim: isToday(id) ? records[id]?.claim : nil)
        }
        // each word that was not met today draws a number for the day
        let day = calendar.days(from: Date(timeIntervalSince1970: 0), to: now)
        let drawn = gaps.prefix(400).filter { !isToday($0) }.map { id -> (WordID, UInt64) in
            var random = SeededGenerator(seed: UInt64(max(0, day)) << 32 | UInt64(id))
            return (id, random.next())
        }
        return drawn.sorted { ($0.1, $0.0) < ($1.1, $1.0) }.lazy.compactMap { id, _ in maker.clue(id).map { WordOfTheDay(word: id, meaning: $0, claim: nil) } }.first
    }
}

/// The words of the Today screen.
public struct Today: Equatable, Sendable {
    public enum Action: Equatable, Sendable { case takeLevelTest, start, goOn, nothing }

    public let action: Action
    public let button: String
    /// What the button leads to.
    public let plan: String
    /// "Level 41 of 100", counted over the whole dictionary.
    public let level: String
    /// The number of families that are known, with its range.
    public let known: String
    public let knownRange: String
    public let finish: String
    public let word: WordOfTheDay?

    public init(_ overview: Overview, session: Session?, hasLevel: Bool, now: Date, calendar: Calendar) {
        let plan = overview.plan
        let parts = [(plan.reviews.count, "review"), (plan.new.count, "new word"), (plan.checks.count, "check")].filter { $0.0 > 0 }.map { count($0.0, $0.1) }
        switch (session, hasLevel) {
        case (let session?, _):
            (action, button, self.plan) = (.goOn, "Continue", "\(count(session.steps.count, "step")) left")
        case (nil, false):
            (action, button, self.plan) = (.takeLevelTest, "Take the Level test", "About 10 minutes. It finds the words you know, so that you never study them.")
        case (nil, true) where plan.isEmpty:
            (action, button, self.plan) = (.nothing, "Nothing to do today", "Come back tomorrow, or take a test.")
        case (nil, true):
            let waiting = plan.waiting > 0 ? ". \(count(plan.waiting, "review")) will wait" : ""
            (action, button, self.plan) = (.start, "Start", "\(parts.joined(separator: ", ")): about \(count(plan.minutes, "minute"))\(waiting)")
        }
        level = "Level \(overview.grade) of 100"
        known = "\(number(about(overview.known.known))) of \(number(overview.known.total))"
        knownRange = "between \(number(about(overview.known.low))) and \(number(about(overview.known.high)))"
        word = overview.word
        finish = overview.forecast.wording(now, calendar: calendar) + (overview.isForecastEarly ? " This becomes more exact after a week of use." : "")
    }
}

extension Forecast {
    /// "Finished between March 2031 and May 2033."
    public func wording(_ now: Date, calendar: Calendar) -> String {
        guard let early, let likely else { return "At this pace the list would take more than a hundred years. Choose more minutes a day, or fewer sets of words." }
        if likely == 0 { return "Your list is finished." }
        let month = { (days: Int) -> String in
            var style = Date.FormatStyle(date: .omitted, time: .omitted).month(.wide).year()
            (style.locale, style.timeZone) = (Locale(identifier: "en_US"), calendar.timeZone)
            return calendar.day(days, after: now).formatted(style)
        }
        guard let late else { return "At this pace you finish after \(month(early))." }
        return month(early) == month(late) ? "At this pace you finish in \(month(early))." : "At this pace you finish between \(month(early)) and \(month(late))."
    }
}

extension AppModel {
    /// Nil until the numbers were worked out.
    public var today: Today? {
        overview.map { Today($0, session: session, hasLevel: learner.level.answers > 0, now: now, calendar: learner.calendar) }
    }

    /// The newest result of a test.
    public func lastResult(of test: Test) -> TestResult? { results.first { $0.kindOfTest == test } }
}

extension TestResult {
    /// The test, without the subject of a Field test.
    public var kindOfTest: Test? { Test(rawValue: test.split(separator: ":").first.map(String.init) ?? "") }
    /// The subject of a Field test.
    public var subject: String? { test.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) }

    public var title: String { [kindOfTest?.title, subject].compactMap { $0 }.joined(separator: ": ") }

    /// "17 of 20", or the share of the dictionary with its range.
    public var wording: String {
        switch kindOfTest {
        case .level: "\(number(right)) words"
        case .pairs: "\(Int(seconds.rounded())) seconds"
        case .audit: "\(percent(low ?? 0)) to \(percent(high ?? 1))"
        case .quickSort: "\(number(right)) of \(number(asked)) known"
        default: "\(number(right)) of \(number(asked))"
        }
    }
}
