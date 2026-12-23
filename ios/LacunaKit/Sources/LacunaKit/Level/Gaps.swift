import Foundation

/// How sure the level must be before a word is assumed known.
public struct AssumedThreshold: Equatable, Sendable {
    public static let steps = [0.95, 0.97, 0.99]
    static let fewestChecks = 20, mostChecks = 60

    public private(set) var value = steps[0]
    private var recent: [Bool] = []

    public init() {}

    /// Counts a check of an assumed word. The threshold goes up one step when misses are more than bad luck can explain.
    public mutating func add(_ wasRight: Bool) {
        recent = recent.suffix(Self.mostChecks - 1) + [wasRight]
        let misses = recent.count { !$0 }
        guard recent.count >= Self.fewestChecks, let step = Self.steps.firstIndex(of: value), step + 1 < Self.steps.count,
              Self.chance(ofAtLeast: misses, in: recent.count, rate: 1 - value) < 0.1 else { return }
        value = Self.steps[step + 1]
        recent = []
    }

    /// The chance of this many misses or more when each check misses at this rate.
    static func chance(ofAtLeast misses: Int, in checks: Int, rate: Double) -> Double {
        var term = pow(1 - rate, Double(checks)), below = 0.0
        for k in 0..<misses {
            below += term
            term *= Double(checks - k) / Double(k + 1) * rate / (1 - rate)
        }
        return 1 - below
    }
}

/// How the dictionary shrinks to what is left to study. All numbers count families, or single words when derived words are studied too.
public struct Funnel: Equatable, Sendable {
    /// Words in the chosen sets, before families are joined.
    public let words: Int
    public let families: Int
    public let counts: [Status: Int]

    public subscript(_ status: Status) -> Int { counts[status] ?? 0 }
    /// Still to be checked or taught.
    public var left: Int { self[.new] + self[.checking] }
    /// Off the list because the user knew them.
    public var alreadyKnown: Int { self[.known] + self[.claimed] + self[.assumed] }
    /// Proven here, by questions or by study.
    public var proven: Int { self[.known] + self[.mastered] }
}
