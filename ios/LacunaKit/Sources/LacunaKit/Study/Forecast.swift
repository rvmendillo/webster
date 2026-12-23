import Foundation

/// When the list will be finished, worked out day by day. Always a range: early and late.
public struct Forecast: Equatable, Sendable {
    /// Days from today, or nil when it would take more than a hundred years.
    public let early: Int?
    public let likely: Int?
    public let late: Int?
    /// New words a day at the start.
    public let wordsPerDay: Double

    /// What the forecast is made from.
    public struct Input: Equatable, Sendable {
        /// Words on the list, and how many of them are probably not known.
        public var words: Double
        public var unknown: Double
        /// The share by which `unknown` may be off.
        public var doubt: Double
        public var minutes: Double
        /// The share of days on which the user studies.
        public var regularity: Double
        /// Reviews already planned: [days from today: how many].
        public var planned: [Int: Double]
        public var pace: Pace
        public var retention: Double

        public init(words: Double, unknown: Double, doubt: Double, minutes: Double, regularity: Double, planned: [Int: Double], pace: Pace, retention: Double) {
            (self.words, self.unknown, self.doubt, self.minutes) = (words, unknown, doubt, minutes)
            (self.regularity, self.planned, self.pace, self.retention) = (regularity, planned, pace, retention)
        }
    }

    static let horizon = 36_500

    public init(_ input: Input) {
        func days(_ unknown: Double, _ minutes: Double) -> (Int?, Double) { Self.run(input, unknown: min(input.words, unknown), minutes: minutes) }
        let time = input.minutes * input.regularity
        (likely, wordsPerDay) = days(input.unknown, time)
        early = days(input.unknown * (1 - input.doubt), min(input.minutes, time * 1.2)).0
        late = days(input.unknown * (1 + input.doubt), time * 0.75).0
    }

    /// Days on which a word that is always right after its first lesson comes back.
    static func returns(_ retention: Double) -> [Int] {
        let scheduler = FSRS(retention: retention)
        var memory = scheduler.review(scheduler.review(nil, .again, after: 0), .good, after: 0), day = 0, out: [Int] = []
        while day < horizon {
            let step = scheduler.interval(memory)
            day += step
            out.append(day)
            memory = scheduler.review(memory, .good, after: step)
        }
        return out
    }

    private static func run(_ input: Input, unknown: Double, minutes: Double) -> (Int?, Double) {
        guard input.words > 0 else { return (0, 0) }
        let budget = minutes * 60, returns = returns(input.retention), perReview = input.pace.review(input.retention)
        let share = unknown / input.words
        let perWord = input.pace.newWord(chance: 1 - share, isCertain: false, proofs: 2)
        var load = [Double](repeating: 0, count: horizon + 1), left = input.words, first = 0.0
        for (day, count) in input.planned { load[min(horizon, max(0, day))] += count }
        for day in 0..<horizon {
            let reviews = min(load[day], budget / perReview)
            load[day + 1] += load[day] - reviews // what does not fit waits for tomorrow
            let new = min(left, max(0, budget - reviews * perReview) / perWord)
            if day == 0 { first = new }
            left -= new
            if left < 0.5 { return (day + 1 + WordRecord.proofDays, first) } // the last words must still be right three weeks later
            for step in returns where day + step <= horizon { load[day + step] += new * share }
        }
        return (nil, first)
    }
}

extension Learner {
    /// The forecast for a number of minutes a day.
    public func forecast(_ now: Date, minutes: Int? = nil) -> Forecast {
        var words = 0.0, unknown = 0.0
        for id in lexicon.ids where isStudied(id) && cards[id] == nil && !status(of: id).isDone {
            words += 1
            unknown += 1 - belief(id)
        }
        var planned: [Int: Double] = [:]
        for (id, card) in cards where isStudied(id) && !skipped.contains(id) { planned[max(0, calendar.days(from: now, to: card.due)), default: 0] += 1 }
        // the last four weeks say how regular the days are; a new user gets the benefit of the doubt
        let first = activeDays.min().map { calendar.days(from: $0, to: now) + 1 } ?? 0, window = min(28, first)
        let active = (0..<window).count { activeDays.contains(calendar.day(-$0, after: now)) }
        let regularity = (Double(active) + 7 * 0.85) / (Double(window) + 7)
        return Forecast(.init(words: words, unknown: unknown, doubt: min(0.5, 0.08 + level.margin), minutes: Double(minutes ?? settings.minutes), regularity: regularity,
                              planned: planned, pace: pace, retention: settings.retention))
    }

    /// The forecast rests on less than a week of use.
    public func isForecastEarly(_ now: Date) -> Bool { activeDays.count < 7 }
}
