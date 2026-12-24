import Foundation

/// A small, repeatable source of randomness (SplitMix64). The same seed gives the same questions, also after the app was closed.
public struct SeededGenerator: RandomNumberGenerator, Codable, Equatable, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Draws words of a given difficulty.
public struct WordPicker: Sendable {
    let lexicon: Lexicon
    /// Family heads, easiest first, without offensive words.
    let words: [WordID]

    /// `field`: only words whose subject was given by a dictionary.
    public init(_ lexicon: Lexicon, tiers: Set<Tier> = Set(Tier.allCases), field: Int? = nil, offensive: Bool = false) {
        self.lexicon = lexicon
        words = (0..<lexicon.count).map { $0 + 1 }
            .filter { id in
                lexicon.isHead(id) && tiers.contains(lexicon.tier(id)) && (offensive || !lexicon.isOffensive(id))
                    && (field == nil || lexicon.field(id) == field && lexicon.hasKnownField(id))
            }
            .sorted { (lexicon.difficulties[$0], $0) < (lexicon.difficulties[$1], $1) }
    }

    /// A word about as hard as this. The search widens until it finds a word that is allowed.
    public func word(near difficulty: Double, _ random: inout some RandomNumberGenerator, where allowed: (WordID) -> Bool) -> WordID? {
        let target = Float(difficulty)
        var low = words.partitioningIndex { lexicon.difficulties[$0] >= target }, high = low
        var width = 40
        while high - low < words.count {
            low = max(0, low - width)
            high = min(words.count, high + width)
            for _ in 0..<12 {
                let id = words[Int.random(in: low..<high, using: &random)]
                if allowed(id) { return id }
            }
            if let id = words[low..<high].shuffled(using: &random).first(where: allowed) { return id }
            width *= 3
        }
        return nil
    }

    /// Words drawn evenly, so that a share of them stands for the whole.
    public func sample(_ count: Int, _ random: inout some RandomNumberGenerator, where allowed: (WordID) -> Bool = { _ in true }) -> [WordID] {
        var found: [WordID] = [], seen = Set<WordID>()
        let possible = words.count <= count * 20 ? words.filter(allowed) : []
        if !possible.isEmpty || words.isEmpty { return Array(possible.shuffled(using: &random).prefix(count)) }
        for _ in 0..<count * 200 where found.count < count {
            let id = words[Int.random(in: 0..<words.count, using: &random)]
            if allowed(id), seen.insert(id).inserted { found.append(id) }
        }
        return found
    }
}

extension RandomAccessCollection {
    /// The first index whose element belongs to the second part, for a collection that is split in two.
    func partitioningIndex(where belongs: (Element) -> Bool) -> Index {
        var low = startIndex, count = self.count
        while count > 0 {
            let half = count / 2, middle = index(low, offsetBy: half)
            if belongs(self[middle]) {
                count = half
            } else {
                low = index(after: middle)
                count -= half + 1
            }
        }
        return low
    }
}
