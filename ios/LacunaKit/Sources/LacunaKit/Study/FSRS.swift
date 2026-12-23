import Foundation

/// How an answer went, as the scheduler counts it.
public enum Grade: Int, Codable, Sendable {
    case again = 1, hard, good
}

/// How well one word is remembered.
public struct Memory: Codable, Equatable, Sendable {
    /// Days until the chance of recall falls to 90%.
    public var stability: Double
    /// From 1, easy, to 10.
    public var difficulty: Double
}

/// FSRS-6, the free spaced repetition scheduler, with its default parameters: https://github.com/open-spaced-repetition/py-fsrs.
/// Time is counted in whole days. The session itself repeats a missed word, so there are no steps of minutes.
public struct FSRS: Sendable {
    static let w = [0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001, 1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014, 1.8729,
                    0.5425, 0.0912, 0.0658, 0.1542]
    static let decay = -w[20]
    static let factor = pow(0.9, 1 / decay) - 1
    static let longestInterval = 36_500.0

    /// The chance of recall at which a word returns.
    public let retention: Double

    public init(retention: Double = 0.9) { self.retention = retention }

    /// The chance that a word is still known after some days.
    public static func recall(_ memory: Memory, after days: Int) -> Double {
        pow(1 + factor * Double(max(0, days)) / memory.stability, decay)
    }

    /// What is remembered after an answer. `memory` is nil the first time.
    public func review(_ memory: Memory?, _ grade: Grade, after days: Int) -> Memory {
        guard let memory else { return Memory(stability: Self.w[grade.rawValue - 1], difficulty: Self.clamp(Self.firstDifficulty(Double(grade.rawValue)))) }
        let stability = days < 1 ? Self.sameDay(memory, grade) : Self.later(memory, grade, recall: Self.recall(memory, after: days))
        return Memory(stability: max(0.001, stability), difficulty: Self.nextDifficulty(memory.difficulty, grade))
    }

    /// Days until the next review, at least one.
    public func interval(_ memory: Memory) -> Int {
        let days = memory.stability / Self.factor * (pow(retention, 1 / Self.decay) - 1)
        return Int(min(Self.longestInterval, max(1, days.rounded(.toNearestOrEven))))
    }

    private static func firstDifficulty(_ grade: Double) -> Double { w[4] - exp(w[5] * (grade - 1)) + 1 }

    private static func clamp(_ difficulty: Double) -> Double { min(10, max(1, difficulty)) }

    private static func nextDifficulty(_ difficulty: Double, _ grade: Grade) -> Double {
        let change = -w[6] * Double(grade.rawValue - 3)
        let damped = difficulty + (10 - difficulty) * change / 9
        return clamp(w[7] * firstDifficulty(4) + (1 - w[7]) * damped)
    }

    private static func sameDay(_ memory: Memory, _ grade: Grade) -> Double {
        let growth = exp(w[17] * (Double(grade.rawValue - 3) + w[18])) * pow(memory.stability, -w[19])
        return memory.stability * (grade == .again ? growth : max(1, growth))
    }

    private static func later(_ memory: Memory, _ grade: Grade, recall: Double) -> Double {
        let (s, d) = (memory.stability, memory.difficulty)
        if grade == .again {
            let forgotten = w[11] * pow(d, -w[12]) * (pow(s + 1, w[13]) - 1) * exp((1 - recall) * w[14])
            return min(forgotten, s / exp(w[17] * w[18]))
        }
        return s * (1 + exp(w[8]) * (11 - d) * pow(s, -w[9]) * (exp((1 - recall) * w[10]) - 1) * (grade == .hard ? w[15] : 1))
    }
}
