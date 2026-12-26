import Foundation

/// What one answer says about how many words someone knows. Only answers about words that were not taught here count.
public enum Evidence: Hashable, Sendable {
    /// "I know it" or "I don't know it", said about a real word.
    case claim(difficulty: Double, field: Int, known: Bool)
    /// What was said about a made-up word.
    case madeUp(claimed: Bool)
    /// A question that was marked. `luck` is the chance to be right without knowing the word.
    /// `claimed`: the same person had just said they know this word, and that claim was counted already.
    case question(difficulty: Double, field: Int, right: Bool, luck: Double, claimed: Bool)

    var place: (difficulty: Double, field: Int)? {
        switch self {
        case .claim(let b, let field, _), .question(let b, let field, _, _, _): (b, field)
        case .madeUp: nil
        }
    }

    /// Answers at nearly the same difficulty say nearly the same, so they can be counted together.
    var rounded: Evidence {
        func near(_ b: Double) -> Double { (b * 10).rounded() / 10 }
        return switch self {
        case .claim(let b, let field, let known): .claim(difficulty: near(b), field: field, known: known)
        case .madeUp: self
        case .question(let b, let field, let right, let luck, let claimed): .question(difficulty: near(b), field: field, right: right, luck: luck, claimed: claimed)
        }
    }

    var inAnySubject: Evidence {
        switch self {
        case .claim(let b, _, let known): .claim(difficulty: b, field: 0, known: known)
        case .madeUp: self
        case .question(let b, _, let right, let luck, let claimed): .question(difficulty: b, field: 0, right: right, luck: luck, claimed: claimed)
        }
    }

    /// How likely this answer is for someone who knows the word with probability `p` and says "I know it" about unknown words at the rate `f`.
    func likelihood(knowing p: Double, falseClaims f: Double) -> Double {
        let slip = 0.02, mistake = 0.03
        switch self {
        case .claim(_, _, let known):
            let yes = p * (1 - slip) + (1 - p) * f
            return known ? yes : 1 - yes
        case .madeUp(let claimed):
            return claimed ? f : 1 - f
        case .question(_, _, let right, let luck, let claimed):
            let known = claimed ? p * (1 - slip) : p, unknown = claimed ? (1 - p) * f : 1 - p
            let correct = known * (1 - mistake) + unknown * luck, wrong = known * mistake + unknown * (1 - luck)
            return (right ? correct : wrong) / (known + unknown)
        }
    }
}

/// How many word families there are at each difficulty and in each subject. All sets count, whatever the user chose to study.
public struct WordBank: Sendable {
    static let lowest = -10.0, step = 0.1, steps = 170
    /// [subject][difficulty step]
    let counts: [[Double]]
    let all: [Double]
    public let total: Int

    public init(difficulties: [(difficulty: Double, field: Int)], fields: Int) {
        var counts = Array(repeating: Array(repeating: 0.0, count: Self.steps), count: max(1, fields))
        for (difficulty, field) in difficulties { counts[field][Self.index(difficulty)] += 1 }
        self.counts = counts
        all = (0..<Self.steps).map { i in counts.reduce(0) { $0 + $1[i] } }
        total = difficulties.count
    }

    public init(_ lexicon: Lexicon) {
        self.init(difficulties: (1...max(1, lexicon.count)).filter { $0 <= lexicon.count && lexicon.isHead($0) }
            .map { (lexicon.difficulty($0), lexicon.field($0)) }, fields: lexicon.fields.count)
    }

    static func index(_ difficulty: Double) -> Int { min(steps - 1, max(0, Int(((difficulty - lowest) / step).rounded()))) }
    static func difficulty(_ index: Int) -> Double { lowest + Double(index) * step }
}

func logistic(_ x: Double) -> Double { 1 / (1 + exp(-x)) }

/// Estimates how likely someone is to know each word, from a few answers.
///
/// Three things are unknown: the person's ability, how sharply knowledge falls as words get harder (the slope), and how
/// often they say "I know it" about a word they do not know. Every combination on a grid has a weight; each answer
/// makes the combinations that explain it heavier (Bayes' rule).
public struct LevelModel: Sendable {
    /// From someone who knows a few hundred words to someone who knows nearly all.
    static let abilities = stride(from: -10.0, through: 7.0001, by: 0.1).map { $0 }
    static let slopes = [0.55, 0.7, 0.85, 1.0, 1.2, 1.5]
    /// At the last one a claim says nothing: this person says "I know it" about every word.
    static let falseClaims = [0.01, 0.03, 0.07, 0.13, 0.22, 0.35, 0.55, 0.8, 0.98]
    /// Real people do not follow a curve exactly, so an answer counts for a little less than the model says…
    static let trust = 0.85
    /// …and more than this many answers count no more than this many.
    static let mostAnswers = 400.0
    /// A Level test measures anew: what was answered before it counts no more than this many answers. With all of a long history on the
    /// scale, a whole test could hardly move the level.
    static let keptAnswers = 20.0
    /// What the curve cannot explain, as a share of all families. It widens the range.
    static let misfit = 0.013

    public let bank: WordBank
    /// The weights before any answer.
    private let start: [Double]
    private var logWeights: [Double]
    /// How many answers the weights stand for, and what those count together.
    private var counted = 0.0, sum = 0.0
    private var byField: [Int: [Evidence: Double]] = [:]
    public private(set) var answers = 0
    /// Families known for each combination of ability and slope.
    private let sizes: [Double]

    /// `older`: the answers from before the last Level test, which count together no more than `most`, or 20.
    public init(bank: WordBank, older: [Evidence] = [], kept most: Double? = nil, evidence: [Evidence] = []) {
        self.bank = bank
        let (a, s, f) = (Self.abilities.count, Self.slopes.count, Self.falseClaims.count)
        var weights = [Double](), sizes = [Double]()
        weights.reserveCapacity(a * s * f)
        for ability in Self.abilities {
            for slope in Self.slopes {
                sizes.append(zip(bank.all, 0...).reduce(0) { $0 + ($1.0 == 0 ? 0 : $1.0 * logistic(slope * (ability - WordBank.difficulty($1.1)))) })
                let common = -pow((ability + 0.7) / 3, 2) / 2 - pow(log(slope / 0.95) / 0.3, 2) / 2
                for rate in Self.falseClaims { weights.append(common - pow(log(rate / 0.05) / 1.3, 2) / 2) }
            }
        }
        (start, logWeights, self.sizes) = (weights, weights, sizes)
        let kept = min(most ?? Self.keptAnswers, Double(older.count))
        counted = kept + Double(evidence.count)
        // thousands of answers become a few hundred different ones, so the app opens fast after years of use
        var together: [Evidence: Double] = [:]
        let light = Self.trust * kept / Double(max(1, older.count)), full = Self.trust * min(1, Self.mostAnswers / max(1, counted))
        for (part, weight) in [(older, light), (evidence, full)] {
            for e in part {
                together[e.rounded.inAnySubject, default: 0] += weight
                note(e, weight)
            }
            sum += weight * Double(part.count)
        }
        for (e, weight) in together { weigh(e, weight) }
        answers = older.count + evidence.count
    }

    /// Makes all answers so far count no more than a few, before a test that measures anew.
    mutating func fade(to kept: Double = keptAnswers) {
        let most = Self.trust * kept
        guard sum > most else { return }
        let part = most / sum
        for i in logWeights.indices { logWeights[i] = start[i] + (logWeights[i] - start[i]) * part }
        byField = byField.mapValues { $0.mapValues { $0 * part } }
        (counted, sum) = (kept, most)
    }

    public mutating func add(_ evidence: Evidence) {
        answers += 1
        counted += 1
        let weight = Self.trust * min(1, Self.mostAnswers / counted)
        sum += weight
        weigh(evidence, weight)
        note(evidence, weight)
    }

    private mutating func note(_ evidence: Evidence, _ weight: Double) {
        if let field = evidence.place?.field { byField[field, default: [:]][evidence.rounded, default: 0] += weight }
    }

    private mutating func weigh(_ evidence: Evidence, _ weight: Double) {
        var i = 0
        let difficulty = evidence.place?.difficulty
        for ability in Self.abilities {
            for slope in Self.slopes {
                let p = difficulty.map { logistic(slope * (ability - $0)) } ?? 0
                for rate in Self.falseClaims {
                    logWeights[i] += weight * log(evidence.likelihood(knowing: p, falseClaims: rate))
                    i += 1
                }
            }
        }
    }

    /// Weights of each ability and slope together, adding up to 1, and the average rate of false claims.
    private func posterior() -> (cells: [(ability: Double, slope: Double, size: Double, weight: Double)], falseClaims: Double) {
        let top = logWeights.max() ?? 0
        var cells: [(ability: Double, slope: Double, size: Double, weight: Double)] = [], sum = 0.0, claims = 0.0, i = 0, cell = 0
        for ability in Self.abilities {
            for slope in Self.slopes {
                var weight = 0.0
                for rate in Self.falseClaims {
                    let w = exp(logWeights[i] - top)
                    weight += w
                    claims += w * rate
                    i += 1
                }
                sum += weight
                if weight > 1e-7 { cells.append((ability, slope, sizes[cell], weight)) }
                cell += 1
            }
        }
        for k in cells.indices { cells[k].weight /= sum }
        return (cells, claims / sum)
    }

    /// An ability drawn at random, each as often as it is likely. The next word of a test is this hard: where an answer says most.
    public func likelyAbility(_ random: inout some RandomNumberGenerator) -> Double {
        let cells = posterior().cells
        var rest = Double.random(in: 0..<1, using: &random)
        for cell in cells {
            rest -= cell.weight
            if rest < 0 { return cell.ability }
        }
        return cells.last?.ability ?? 0
    }

    /// Everything the app shows and uses about the level at this moment.
    public func level() -> Level {
        let (cells, claims) = posterior()
        let ability = cells.reduce(0) { $0 + $1.weight * $1.ability }, slope = cells.reduce(0) { $0 + $1.weight * $1.slope }
        let kept = cells.filter { $0.weight > 1e-4 }, keptWeight = kept.reduce(0) { $0 + $1.weight }
        func table(offset: Double) -> [Float] {
            (0..<WordBank.steps).map { i in
                let b = WordBank.difficulty(i)
                return Float(kept.reduce(0) { $0 + $1.weight * logistic($1.slope * ($1.ability + offset - b)) } / keptWeight)
            }
        }
        let common = table(offset: 0)
        var tables: [Int: [Float]] = [:], offsets: [Int: Double] = [:], shift = 0.0
        for (field, evidence) in byField {
            let offset = Self.offset(evidence, ability: ability, slope: slope, falseClaims: claims)
            guard abs(offset) >= 0.05, field < bank.counts.count else { continue }
            let own = table(offset: offset)
            offsets[field] = offset
            tables[field] = own
            shift += zip(bank.counts[field], zip(own, common)).reduce(0) { $0 + $1.0 * Double($1.1.0 - $1.1.1) }
        }
        let mean = cells.reduce(0) { $0 + $1.weight * $1.size }
        let spread = cells.reduce(0) { $0 + $1.weight * pow($1.size - mean, 2) } + pow(Self.misfit * Double(bank.total), 2)
        let half = 1.645 * spread.squareRoot(), total = Double(bank.total)
        let known = min(total, max(0, mean + shift))
        return Level(total: bank.total, known: known, low: max(0, known - half), high: min(total, known + half), ability: ability, falseClaims: claims, answers: answers,
                     offsets: offsets, common: common, tables: tables)
    }

    /// How much better or worse someone is in one subject than in general. Without answers it is 0, and a few answers move it a little.
    static func offset(_ evidence: [Evidence: Double], ability: Double, slope: Double, falseClaims: Double) -> Double {
        let steps = stride(from: -2.5, through: 2.51, by: 0.25).map { $0 }
        let logs = steps.map { offset in
            evidence.reduce(-pow(offset / 0.6, 2) / 2) { sum, item in
                guard let b = item.key.place?.difficulty else { return sum }
                return sum + item.value * log(item.key.likelihood(knowing: logistic(slope * (ability + offset - b)), falseClaims: falseClaims))
            }
        }
        let top = logs.max() ?? 0, weights = logs.map { exp($0 - top) }
        return zip(steps, weights).reduce(0) { $0 + $1.0 * $1.1 } / weights.reduce(0, +)
    }
}

/// How many word families someone knows, and the chance that they know any one word.
public struct Level: Sendable {
    /// The families of the whole dictionary: 100%.
    public let total: Int
    /// The best estimate, and the range that holds the truth nine times out of ten.
    public let known: Double, low: Double, high: Double
    public let ability: Double
    /// How often "I know it" was said about words that were not known.
    public let falseClaims: Double
    public let answers: Int
    /// Subjects in which the level differs from the general one.
    public let offsets: [Int: Double]
    let common: [Float]
    let tables: [Int: [Float]]

    public func chance(difficulty: Double, field: Int) -> Double {
        let table = tables[field] ?? common, place = (difficulty - WordBank.lowest) / WordBank.step
        let i = min(WordBank.steps - 2, max(0, Int(place))), part = min(1, max(0, place - Double(i)))
        return Double(table[i]) * (1 - part) + Double(table[i + 1]) * part
    }

    public func chance(of id: WordID, in lexicon: Lexicon) -> Double {
        chance(difficulty: lexicon.difficulty(id), field: lexicon.field(id))
    }

    /// The share of the families of one subject that are known.
    public func share(ofField field: Int, in bank: WordBank) -> Double {
        let counts = bank.counts[field], table = tables[field] ?? common
        return zip(counts, table).reduce(0) { $0 + $1.0 * Double($1.1) } / max(1, counts.reduce(0, +))
    }

    /// The share of the dictionary as a whole number from 0 to 99. Only proof of every word makes it 100: see `Learner.grade`.
    public static func grade(_ known: Double, of total: Int) -> Int { min(99, max(0, Int(100 * known / Double(max(1, total))))) }
    public var grade: Int { Self.grade(known, of: total) }

    /// The same with one decimal, "37.4": while a test runs, every answer can be seen to move it.
    public var exactGrade: String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), min(99, max(0, (1000 * known / Double(max(1, total))).rounded(.down) / 10))) }

    /// Half the width of the range, as a share of the dictionary.
    public var margin: Double { (high - low) / 2 / Double(max(1, total)) }
}
