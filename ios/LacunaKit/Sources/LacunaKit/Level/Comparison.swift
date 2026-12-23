import Foundation

/// How a level compares with exams around the world and with native speakers. It is about the size of the vocabulary only.
public struct Comparison: Equatable, Sendable {
    /// The words of one level of the Common European Framework, and the share of them that is known.
    public struct Step: Equatable, Sendable, Identifiable {
        public let level: CEFR
        public let share: Double
        public var id: Int { level.rawValue }
    }

    public struct Row: Equatable, Sendable, Identifiable {
        public let exam: Exam
        /// Whether the vocabulary is as large as the exam expects.
        public let isReached: Bool
        /// The share known of as many of the commonest words as the syllabus names.
        public let share: Double?
        public var id: Int { exam.id }
    }

    public struct Natives: Equatable, Sendable, Identifiable {
        public let exam: Exam
        /// Of 100 people, how many know fewer words. The range follows from the range of the level.
        public let below: Int, low: Int, high: Int
        public var id: Int { exam.id }
    }

    /// Of the 5,000 commonest words, so many are known.
    public let common: Double
    public let level: CEFR
    public let steps: [Step]
    public let exams: [Row]
    public let natives: [Natives]

    static let commonest = 5000
    /// The words known of the 5,000 commonest from which each level starts (Milton and Alexiou, 2009; halfway where their ranges leave a gap).
    static let sizes: [(CEFR, Double)] = [(.a1, 0), (.a2, 1500), (.b1, 2625), (.b2, 3250), (.c1, 3750), (.c2, 4500)]
    /// A syllabus is covered when so many of its words are known.
    static let covered = 0.9

    public init(_ level: Level, lexicon: Lexicon) {
        // the words of the Core set in order of use, and how many of the first ones are known
        var known = [0.0], words = [Int](repeating: 0, count: CEFR.allCases.count + 1), graded = [Double](repeating: 0, count: words.count)
        for id in lexicon.ids where lexicon.tier(id) == .core {
            let chance = level.chance(of: id, in: lexicon)
            known.append(known[known.count - 1] + chance)
            if let step = lexicon.cefr(id)?.rawValue {
                words[step] += 1
                graded[step] += chance
            }
        }
        let total = Double(known.count - 1), all = known[known.count - 1]
        func share(ofFirst n: Int) -> Double { known[min(n, known.count - 1)] / Double(max(1, min(n, known.count - 1))) }

        let common = share(ofFirst: Self.commonest) * Double(Self.commonest), reached = Self.sizes.last { common >= $0.1 }?.0 ?? .a1
        (self.common, self.level) = (common, reached)
        steps = CEFR.allCases.map { Step(level: $0, share: graded[$0.rawValue] / Double(max(1, words[$0.rawValue]))) }
        var rows: [Row] = [], natives: [Natives] = []
        for exam in lexicon.exams() {
            switch exam.measure {
            case .words(let size): rows.append(Row(exam: exam, isReached: share(ofFirst: size) >= Self.covered, share: share(ofFirst: size)))
            case .level(let needed): rows.append(Row(exam: exam, isReached: reached >= needed, share: nil))
            case .natives(let low, let middle, let high):
                func below(_ known: Double) -> Int { Self.percentile(known, low: Double(low), middle: Double(middle), high: Double(high)) }
                natives.append(Natives(exam: exam, below: below(all), low: below(all - level.margin * total), high: below(all + level.margin * total)))
            }
        }
        (exams, self.natives) = (rows, natives)
    }

    /// Where a number stands among people of whom 5% are under `low`, half under `middle` and 95% under `high`: from 1 to 99.
    static func percentile(_ x: Double, low: Double, middle: Double, high: Double) -> Int {
        let spread = (x < middle ? middle - low : high - middle) / 1.645
        return min(99, max(1, Int((50 * (1 + erf((x - middle) / spread / 2.0.squareRoot()))).rounded())))
    }
}

extension Learner {
    /// Nil until a test said something about the level.
    public func comparison() -> Comparison? { level.answers == 0 ? nil : Comparison(level, lexicon: lexicon) }
}
