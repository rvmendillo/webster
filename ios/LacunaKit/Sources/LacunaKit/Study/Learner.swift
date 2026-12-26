import Foundation

/// The person who learns: their answers, their level, and where each word stands because of them.
/// It holds no file. Everything that changes it returns what has to be saved.
public struct Learner: Sendable {
    public let lexicon: Lexicon
    public let bank: WordBank
    public let calendar: Calendar
    public private(set) var records: [WordID: WordRecord] = [:]
    public private(set) var cards: [WordID: Card] = [:]
    public private(set) var skipped: Set<WordID> = []
    public private(set) var model: LevelModel
    public private(set) var level: Level
    public private(set) var threshold = AssumedThreshold()
    public private(set) var pace = Pace()
    /// How many answers were given on each day. The days are midnights.
    public private(set) var days: [Date: Int] = [:]
    /// Right answers and all answers of each kind.
    public private(set) var scores: [Kind: Score] = [:]
    public private(set) var settings: Settings
    /// The last Level test had no mistake, and there was none since.
    public private(set) var hasPerfectTest = false
    /// Goes up with every change, to tell whether something that was worked out before still holds.
    public private(set) var edition = 0

    public struct Score: Equatable, Sendable {
        public var right = 0
        public var asked = 0
        public var share: Double { asked == 0 ? 0 : Double(right) / Double(asked) }
    }

    /// Works everything out from the kept answers. Words that are not in this version of the word database wait in the file.
    /// `edition`: where to count on from, when this learner takes the place of another.
    public init(lexicon: Lexicon, bank: WordBank, calendar: Calendar, saved: SavedProgress = SavedProgress(), edition: Int = 0) {
        self.lexicon = lexicon
        self.bank = bank
        self.calendar = calendar
        self.edition = edition
        settings = saved.settings
        for card in saved.cards { if let id = lexicon.number(of: card.word) { cards[id] = card } }
        skipped = Set(saved.marks.filter { $0.value == .skipped }.keys.compactMap(lexicon.number))
        model = LevelModel(bank: bank)
        level = model.level()
        var older: [Evidence] = [], evidence: [Evidence] = []
        // As in the test itself: when it asked questions, its pages only said where to begin. A later test that was left half way is not it.
        let test = saved.lastLevelTest
        func isPart(_ answer: Answer) -> Bool { test.map { answer.place == .levelTest && answer.date >= $0.start && answer.date <= $0.end } ?? false }
        // the questions after pages of sentences check words of those pages, and count together with them
        let onPages = Set(saved.answers.filter { $0.kind == .claim && isPart($0) }.map(\.word))
        func measures(_ answer: Answer) -> Bool { answer.kind.showsLevel && !onPages.contains(answer.word) }
        let hadQuestions = saved.answers.contains { isPart($0) && measures($0) }
        for answer in saved.answers {
            if let found = self.evidence(answer) {
                if let test, answer.date < test.start || hadQuestions && isPart(answer) && !measures(answer) { older.append(found) } else { evidence.append(found) }
            }
            keep(answer)
        }
        if let test, test.isPerfect { hasPerfectTest = !saved.answers.contains { $0.date >= test.start && Self.isMistake($0) } }
        if !older.isEmpty || !evidence.isEmpty {
            model = LevelModel(bank: bank, older: older, kept: hadQuestions ? LevelTest.startAnswers : LevelModel.keptAnswers, evidence: evidence)
            level = model.level()
        }
    }

    // MARK: where words stand

    /// The chance that a word is known, from the level and from everything answered about it.
    public func belief(_ id: WordID) -> Double {
        let chance = level.chance(of: id, in: lexicon)
        return records[id]?.belief(chance, falseClaims: level.falseClaims) ?? chance
    }

    public func status(of id: WordID) -> Status {
        if skipped.contains(id) { return .skipped }
        let record = records[id]
        if cards[id] != nil { return record?.isMastered(settings.bar, hasContext: lexicon.hasContext(id)) == true ? .mastered : .learning }
        guard let record else { return !settings.checksEveryWord && level.answers > 0 && level.chance(of: id, in: lexicon) >= threshold.value ? .assumed : .new }
        if record.isProven(settings.bar, hasContext: lexicon.hasContext(id), trustsClaims: !settings.checksEveryWord) { return .known }
        if !settings.checksEveryWord, belief(id) >= threshold.value { return record.claim == true ? .claimed : .assumed }
        return record.claim == true || !record.rightKinds.isEmpty ? .checking : .new
    }

    /// A gap that is certain: the user said so or missed it, so no check is needed before its lesson.
    public func isCertainGap(_ id: WordID) -> Bool { records[id].map { $0.wasMissed || $0.claim == false } ?? false }

    /// In a chosen set, and not hidden.
    func isWanted(_ id: WordID) -> Bool { settings.tiers.contains(lexicon.tier(id)) && (settings.includesOffensive || !lexicon.isOffensive(id)) }

    /// Whether a word is one to master: wanted, and the head of its family unless derived words count too.
    public func isStudied(_ id: WordID) -> Bool { isWanted(id) && (settings.includesDerived || lexicon.isHead(id)) }

    /// The word that is studied for this one: itself, or the head of its family.
    public func studied(for id: WordID) -> WordID { settings.includesDerived || cards[id] != nil ? id : lexicon.head(id) }

    public func funnel() -> Funnel {
        var counts: [Status: Int] = [:], words = 0, families = 0
        for id in lexicon.ids where settings.tiers.contains(lexicon.tier(id)) {
            words += 1
            guard isStudied(id) else { continue }
            families += 1
            counts[status(of: id), default: 0] += 1
        }
        return Funnel(words: words, families: families, counts: counts)
    }

    /// The families of the whole dictionary that are known now: the level, corrected by what was proven, missed and learned.
    public func known(_ now: Date) -> Estimate {
        var shift = 0.0
        for id in Set(records.keys).union(cards.keys) where lexicon.isHead(id) {
            let chance = level.chance(of: id, in: lexicon)
            if let card = cards[id] {
                shift += FSRS.recall(card.memory, after: calendar.days(from: card.last, to: now)) - chance
            } else {
                shift += belief(id) - chance
            }
        }
        let total = Double(bank.total)
        func inside(_ x: Double) -> Double { min(total, max(0, x + shift)) }
        return Estimate(total: bank.total, known: inside(level.known), low: inside(level.low), high: inside(level.high))
    }

    /// The level from 0 to 100. 100 means every word: a Level test without a mistake and none since, or every family proven by right answers.
    public func grade(_ now: Date) -> Int { hasPerfectTest || provenFamilies == bank.total ? 100 : Level.grade(known(now).known, of: bank.total) }

    /// Families proven by right answers, or mastered.
    public var provenFamilies: Int {
        Set(records.keys).union(cards.keys).count { id in
            guard lexicon.isHead(id), let record = records[id] else { return false }
            let hasContext = lexicon.hasContext(id)
            return cards[id] == nil ? record.isProven(settings.bar, hasContext: hasContext, trustsClaims: false) : record.isMastered(settings.bar, hasContext: hasContext)
        }
    }

    /// Families that a question was asked about at least once.
    public var testedFamilies: Int { records.count { lexicon.isHead($0.key) && $0.value.right + $0.value.wrong > 0 } }

    /// Words to study, those first that are met most often without being known. Words that are surely known, which are here only when
    /// every word is checked, come last.
    public func gaps() -> [WordID] {
        lexicon.ids.filter { isStudied($0) && cards[$0] == nil && !status(of: $0).isDone }
            .map { id in
                let belief = belief(id)
                return (id, lexicon.usefulness(id) + log10(1 - min(0.999, belief)) - (belief >= threshold.value ? 100 : 0))
            }
            .sorted { ($0.1, $1.0) > ($1.1, $0.0) }.map(\.0)
    }

    /// Words of the list that nothing is known about, the most common first. For sorting by hand.
    public func unsorted(limit: Int) -> [WordID] {
        Array(lexicon.ids.lazy.filter { isStudied($0) && records[$0] == nil && status(of: $0) == .new }.prefix(limit))
    }

    /// Words that were taken off the list without proof: the least certain ones of a random choice.
    public func unproven(_ count: Int, _ random: inout some RandomNumberGenerator) -> [WordID] {
        var found: [WordID: Double] = [:]
        for _ in 0..<count * 60 where found.count < count * 8 {
            let id = Int.random(in: lexicon.ids, using: &random)
            guard isStudied(id), found[id] == nil, records[id]?.rightKinds.isEmpty ?? true else { continue }
            let status = status(of: id)
            if status == .assumed || status == .claimed { found[id] = belief(id) }
        }
        return found.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.prefix(count).map(\.key)
    }

    /// Taught words whose day has come, those most likely to be forgotten first.
    public func due(_ now: Date) -> [WordID] {
        let end = calendar.day(1, after: now)
        return cards.filter { $0.value.due < end && isWanted($0.key) && !skipped.contains($0.key) }
            .map { ($0.key, FSRS.recall($0.value.memory, after: calendar.days(from: $0.value.last, to: now))) }
            .sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.0)
    }

    /// Days in a row with an answer, up to today or yesterday.
    public func streak(_ now: Date) -> Int {
        var day = calendar.startOfDay(for: now), count = 0
        if days[day] == nil { day = calendar.day(-1, after: day) }
        while days[day] != nil {
            count += 1
            day = calendar.day(-1, after: day)
        }
        return count
    }

    // MARK: changes

    /// Keeps answers, moves the schedule of the words that were taught, and learns about the level.
    public mutating func add(_ answers: [Answer]) -> [Change] {
        edition += 1
        let before = model.answers, changes = answers.flatMap { take($0) }
        if model.answers > before { level = model.level() }
        return changes
    }

    public mutating func add(_ answer: Answer) -> [Change] { add([answer]) }

    private mutating func take(_ answer: Answer) -> [Change] {
        var changes = [Change.answer(answer)]
        if let id = lexicon.number(of: answer.word), let old = cards[id], answer.kind.skill != nil {
            let scheduler = FSRS(retention: settings.retention)
            let memory = scheduler.review(old.memory, answer.grade, after: calendar.days(from: old.last, to: answer.date))
            let card = Card(word: old.word, memory: memory, last: answer.date, due: calendar.day(scheduler.interval(memory), after: answer.date), taught: old.taught)
            cards[id] = card
            changes.append(.card(card))
        }
        if let evidence = evidence(answer) { model.add(evidence) }
        keep(answer)
        return changes
    }

    /// Takes over what a Level test found out. Its answers were added one by one already; now they count for more than all before them.
    mutating func measured(_ model: LevelModel, isPerfect: Bool) {
        edition += 1
        hasPerfectTest = isPerfect
        self.model = model
        level = model.level()
    }

    /// Notes that a lesson was read. The word returns tomorrow at the latest.
    public mutating func teach(_ id: WordID, at date: Date) -> [Change] {
        guard cards[id] == nil else { return [] }
        edition += 1
        let scheduler = FSRS(retention: settings.retention), memory = scheduler.review(nil, .again, after: 0)
        let card = Card(word: lexicon.text(id), memory: memory, last: date, due: calendar.day(scheduler.interval(memory), after: date), taught: date)
        cards[id] = card
        return [.card(card)]
    }

    public mutating func skip(_ id: WordID, _ skip: Bool) -> [Change] {
        edition += 1
        if skip { skipped.insert(id) } else { skipped.remove(id) }
        return [.mark(lexicon.text(id), skip ? .skipped : nil)]
    }

    public mutating func change(_ settings: Settings) -> [Change] {
        edition += 1
        self.settings = settings
        return [.settings(settings)]
    }

    /// The numbers of today, for the chart.
    public func note(_ now: Date) -> DayNote {
        let mastered = cards.keys.count { status(of: $0) == .mastered }, known = known(now)
        return DayNote(day: calendar.startOfDay(for: now), known: known.known, low: known.low, high: known.high, mastered: mastered, learning: cards.count - mastered)
    }

    /// "I don't know it", or a wrong answer about a word.
    private static func isMistake(_ answer: Answer) -> Bool { !answer.isRight && answer.kind != .madeUp && answer.kind != .wordParts }

    private mutating func keep(_ answer: Answer) {
        if Self.isMistake(answer) { hasPerfectTest = false }
        days[calendar.startOfDay(for: answer.date), default: 0] += 1
        pace.add(answer)
        if answer.kind != .claim, answer.kind != .madeUp {
            scores[answer.kind, default: Score()].asked += 1
            scores[answer.kind, default: Score()].right += answer.isRight ? 1 : 0
        }
        guard let id = lexicon.number(of: answer.word) else { return }
        if answer.place == .assumedCheck { threshold.add(answer.isRight) }
        records[id, default: WordRecord()].add(answer, calendar: calendar)
    }

    /// What an answer says about the level: only the first claim and the first question about a word, before anything was taught.
    private func evidence(_ answer: Answer) -> Evidence? {
        if answer.kind == .madeUp { return .madeUp(claimed: !answer.isRight) }
        guard let id = lexicon.number(of: answer.word), cards[id].map({ answer.date < $0.taught }) ?? true else { return nil }
        let record = records[id], difficulty = lexicon.difficulty(id), field = lexicon.field(id)
        if answer.kind == .claim { return record == nil ? .claim(difficulty: difficulty, field: field, known: answer.isRight) : nil }
        guard answer.kind.showsLevel, record.map({ $0.right + $0.wrong == 0 && $0.claim != false }) ?? true else { return nil }
        return .question(difficulty: difficulty, field: field, right: answer.isRight, luck: answer.kind.luck, claimed: record?.claim == true)
    }
}

/// How many families are known, and the range that holds the truth nine times out of ten.
public struct Estimate: Equatable, Sendable {
    public let total: Int
    public let known: Double, low: Double, high: Double
    public var share: Double { known / Double(max(1, total)) }
}
