import Foundation

/// Where a word stands.
public enum Status: Int, CaseIterable, Codable, Sendable {
    /// A gap: nothing says that it is known.
    case new
    /// Some answers were right, or the user says they know it, but that is not enough yet.
    case checking
    /// The level makes it nearly certain.
    case assumed
    /// The user says so, and their record makes it believable.
    case claimed
    /// Proven by questions, with no lesson.
    case known
    /// Taught, and on its way.
    case learning
    /// Taught, and still right three weeks later.
    case mastered
    case skipped

    public var title: String {
        switch self {
        case .new: "To learn"
        case .checking: "Being checked"
        case .assumed: "Assumed known"
        case .claimed: "You say you know it"
        case .known: "Known"
        case .learning: "Learning"
        case .mastered: "Mastered"
        case .skipped: "Skipped"
        }
    }

    /// Off the study list.
    public var isDone: Bool { self != .new && self != .checking && self != .learning }
}

/// What the answers about one word show.
public struct WordRecord: Equatable, Sendable {
    /// Days between the first right answer and the one that proves it lasted.
    public static let proofDays = 21

    /// The first right answer of each skill since its last mistake.
    public private(set) var passed: [Skill: Date] = [:]
    /// Skills that were still right three weeks after they were passed.
    public private(set) var held: Set<Skill> = []
    /// Kinds of question that were answered right since the last mistake, about knowledge the user brought along.
    public private(set) var rightKinds: Set<Kind> = []
    /// What the user said: "I know it" or "I don't know it".
    public private(set) var claim: Bool?
    public private(set) var wasMissed = false
    public private(set) var right = 0, wrong = 0
    public private(set) var last: Date?
    public private(set) var lastKind: Kind?

    public init() {}

    public mutating func add(_ answer: Answer, calendar: Calendar) {
        last = max(last ?? answer.date, answer.date)
        if answer.kind == .claim {
            claim = answer.isRight
            return
        }
        guard let skill = answer.kind.skill else { return } // word parts say nothing about the word itself
        lastKind = answer.kind
        guard answer.isRight else {
            wrong += 1
            wasMissed = true
            rightKinds = []
            passed[skill] = nil
            held.remove(skill)
            return
        }
        right += 1
        rightKinds.insert(answer.kind)
        // who writes a word from its meaning knows the meaning; a few words can be asked in no other way
        for skill in answer.kind == .recall ? [.recall, .meaning] : [skill] {
            if let first = passed[skill] {
                if calendar.days(from: first, to: answer.date) >= Self.proofDays { held.insert(skill) }
            } else {
                passed[skill] = answer.date
            }
        }
    }

    /// The skills the bar asks for. A word without a usable sentence is excused from context.
    static func skills(_ bar: Bar, hasContext: Bool) -> [Skill] { bar.skills.filter { hasContext || $0 != .context } }

    /// Known without a lesson: every skill was right, with two proofs of different kinds. "I know it" is one of them.
    /// A few words can be asked in one way only: for those, three right answers.
    func isProven(_ bar: Bar, hasContext: Bool, trustsClaims: Bool = true) -> Bool {
        !wasMissed && Self.skills(bar, hasContext: hasContext).allSatisfy { passed[$0] != nil } && (rightKinds.count + (trustsClaims && claim == true ? 1 : 0) >= 2 || right >= 3)
    }

    func isMastered(_ bar: Bar, hasContext: Bool) -> Bool { Self.skills(bar, hasContext: hasContext).allSatisfy(held.contains) }

    /// The chance that the word is known, after what the level says (`chance`) and what the answers say.
    func belief(_ chance: Double, falseClaims: Double) -> Double {
        if wasMissed { return 0.02 }
        var p = min(0.9999, max(0.0001, chance))
        func weigh(_ known: Double, _ unknown: Double) { p = p * known / (p * known + (1 - p) * unknown) }
        if let claim { claim ? weigh(0.98, falseClaims) : weigh(0.02, 1 - falseClaims) }
        for kind in rightKinds { weigh(0.97, kind.luck) }
        return p
    }
}

extension Calendar {
    /// Midnights between two moments: 23:00 to 01:00 is one day.
    func days(from: Date, to: Date) -> Int {
        dateComponents([.day], from: startOfDay(for: from), to: startOfDay(for: to)).day ?? 0
    }

    func day(_ days: Int, after date: Date) -> Date {
        self.date(byAdding: .day, value: days, to: startOfDay(for: date)) ?? date.addingTimeInterval(Double(days) * 86_400)
    }
}
