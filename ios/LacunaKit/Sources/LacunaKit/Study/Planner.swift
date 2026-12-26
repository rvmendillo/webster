import Foundation

/// How long this person takes, in seconds. It starts with a guess and follows their last answers.
public struct Pace: Equatable, Sendable {
    static let kept = 60
    private var choices: [Double] = [], typed: [Double] = []

    public init() {}

    mutating func add(_ answer: Answer) {
        guard answer.kind.skill != nil, answer.kind != .passage, answer.seconds > 0.5 else { return }
        let seconds = min(90, answer.seconds)
        if answer.kind.isTyped { typed = typed.suffix(Self.kept - 1) + [seconds] } else { choices = choices.suffix(Self.kept - 1) + [seconds] }
    }

    /// One question with its feedback.
    public var question: Double { Self.middle(choices, first: 9) + 2.5 }
    public var typing: Double { Self.middle(typed, first: 12) + 2.5 }
    /// Reading a lesson.
    public let lesson = 20.0

    /// The median, together with a first guess that counts like ten answers.
    private static func middle(_ values: [Double], first: Double) -> Double {
        let sorted = (values + Array(repeating: first, count: 10)).sorted()
        return sorted[sorted.count / 2]
    }

    /// A word that is due. One in ten is missed, taught and asked again.
    func review(_ retention: Double) -> Double { question + (1 - retention) * (lesson + question) }
    /// A word from the list: a check that ends it when it is known, or a lesson and another question when it is not.
    func newWord(chance: Double, isCertain: Bool, proofs: Int) -> Double {
        isCertain ? lesson + question : chance * Double(proofs) * question + (1 - chance) * (1.3 * question + lesson + question)
    }
}

/// What to do today.
public struct Plan: Equatable, Sendable {
    public let reviews: [WordID]
    public let new: [WordID]
    public let checks: [WordID]
    /// Reviews that do not fit today.
    public let waiting: Int
    public let seconds: Double

    public var isEmpty: Bool { reviews.isEmpty && new.isEmpty && checks.isEmpty }
    public var minutes: Int { max(1, Int((seconds / 60).rounded())) }
}

extension Learner {
    static let checksPerSession = 5

    /// Fits the chosen minutes: reviews first, then new words, then checks of words that were assumed known.
    public func plan(_ now: Date, minutes: Int? = nil, seed: UInt64, gaps: [WordID]? = nil) -> Plan {
        var random = SeededGenerator(seed: seed)
        let budget = Double(minutes ?? settings.minutes) * 60
        let checks = unproven(min(Self.checksPerSession, max(1, Int(budget / 180))), &random)
        var seconds = Double(checks.count) * pace.question
        let due = due(now), perReview = pace.review(settings.retention)
        let reviews = Array(due.prefix(max(0, Int(((budget - seconds) / perReview).rounded(.up)))))
        seconds += Double(reviews.count) * perReview
        var new: [WordID] = []
        if reviews.count == due.count, seconds < budget {
            let proofs = max(2, settings.bar.skills.count)
            for id in gaps ?? self.gaps() {
                let cost = pace.newWord(chance: belief(id), isCertain: isCertainGap(id), proofs: proofs)
                guard seconds + cost / 2 < budget else { break }
                new.append(id)
                seconds += cost
            }
        }
        return Plan(reviews: reviews, new: new, checks: checks, waiting: due.count - reviews.count, seconds: seconds)
    }
}
