import Foundation

/// The person who learns: their answers, their level, and where each word stands because of them.
public struct Learner: Sendable {
    public let lexicon: Lexicon
    public let store: ProgressStore
    public let calendar: Calendar
    public private(set) var records: [WordID: WordRecord] = [:]
    public private(set) var cards: [WordID: Card] = [:]
    public private(set) var skipped: Set<WordID> = []
    public private(set) var model: LevelModel
    public private(set) var level: Level
    public private(set) var threshold = AssumedThreshold()
    public private(set) var pace = Pace()
    /// Days with at least one answer, as midnights.
    public private(set) var activeDays: Set<Date> = []
    public private(set) var settings: Settings

    /// Works everything out from the kept answers. Words that are not in this version of the word database wait in the file.
    public init(lexicon: Lexicon, store: ProgressStore, bank: WordBank, calendar: Calendar) throws {
        self.lexicon = lexicon
        self.store = store
        self.calendar = calendar
        settings = try store.value(Settings.self, for: "settings") ?? Settings()
        for card in try store.cards() { if let id = lexicon.number(of: card.word) { cards[id] = card } }
        skipped = Set(try store.marks().filter { $0.value == .skipped }.keys.compactMap(lexicon.number))
        var evidence: [Evidence] = []
        model = LevelModel(bank: bank)
        level = model.level()
        for answer in try store.answers() {
            if let found = Self.evidence(answer, before: lexicon.number(of: answer.word).flatMap { records[$0] }, in: lexicon) { evidence.append(found) }
            keep(answer)
        }
        if !evidence.isEmpty {
            model = LevelModel(bank: bank, evidence: evidence)
            level = model.level()
        }
    }

    // MARK: where words stand

    public func hasContext(_ id: WordID) -> Bool { lexicon.hasContext(id) }

    /// The chance that a word is known, from the level and from everything answered about it.
    public func belief(_ id: WordID) -> Double {
        let chance = level.chance(of: id, in: lexicon)
        return records[id]?.belief(chance, falseClaims: level.falseClaims) ?? chance
    }

    public func status(of id: WordID) -> Status {
        if skipped.contains(id) { return .skipped }
        let record = records[id]
        if cards[id] != nil { return record?.isMastered(settings.bar, hasContext: hasContext(id)) == true ? .mastered : .learning }
        guard let record else { return level.answers > 0 && level.chance(of: id, in: lexicon) >= threshold.value ? .assumed : .new }
        if record.isProven(settings.bar, hasContext: hasContext(id)) { return .known }
        if belief(id) >= threshold.value { return record.claim == true ? .claimed : .assumed }
        return record.claim == true || !record.rightKinds.isEmpty ? .checking : .new
    }

    /// A gap that is certain: the user said so or missed it, so no check is needed before its lesson.
    public func isCertainGap(_ id: WordID) -> Bool { records[id].map { $0.wasMissed || $0.claim == false } ?? false }

    /// Whether a word is one to master: in a chosen set, and the head of its family unless derived words count too.
    public func isStudied(_ id: WordID) -> Bool {
        settings.tiers.contains(lexicon.tier(id)) && (settings.includesDerived || lexicon.isHead(id)) && (settings.includesOffensive || !lexicon.isOffensive(id))
    }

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

    /// Words to study, those first that are met most often without being known.
    public func gaps() -> [WordID] {
        lexicon.ids.filter { isStudied($0) && !status(of: $0).isDone && cards[$0] == nil }
            .map { ($0, lexicon.usefulness($0) + log10(1 - min(0.999, belief($0)))) }
            .sorted { ($0.1, $1.0) > ($1.1, $0.0) }.map(\.0)
    }

    /// Words of the list that the user can sort by hand, the most common first.
    public func unsorted(limit: Int, after: Set<WordID> = []) -> [WordID] {
        Array(lexicon.ids.lazy.filter { isStudied($0) && records[$0] == nil && cards[$0] == nil && !after.contains($0) && status(of: $0) == .new }.prefix(limit))
    }

    /// Words taken off the list without proof, a few of the least certain ones among a random choice.
    public func toVerify(_ count: Int, _ random: inout some RandomNumberGenerator) -> [WordID] {
        var found: [WordID: Double] = [:]
        for _ in 0..<count * 60 where found.count < count * 8 {
            let id = Int.random(in: 1...max(1, lexicon.count), using: &random)
            guard id <= lexicon.count, isStudied(id), found[id] == nil, records[id]?.rightKinds.isEmpty ?? true else { continue }
            let status = status(of: id)
            if status == .assumed || status == .claimed { found[id] = belief(id) }
        }
        return found.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.prefix(count).map(\.key)
    }

    /// Taught words whose day has come, those most likely to be forgotten first.
    public func due(_ now: Date) -> [WordID] {
        let end = calendar.day(1, after: now)
        return cards.filter { $0.value.due < end && isStudied($0.key) && !skipped.contains($0.key) }
            .map { ($0.key, FSRS.recall($0.value.memory, after: calendar.days(from: $0.value.last, to: now))) }
            .sorted { ($0.1, $0.0) < ($1.1, $1.0) }.map(\.0)
    }

    /// Days in a row with an answer, up to today or yesterday.
    public func streak(_ now: Date) -> Int {
        var day = calendar.startOfDay(for: now), count = 0
        if !activeDays.contains(day) { day = calendar.day(-1, after: day) }
        while activeDays.contains(day) {
            count += 1
            day = calendar.day(-1, after: day)
        }
        return count
    }

    // MARK: changes, each saved at once

    /// Keeps an answer, moves the schedule of the word when it has one, and learns about the level.
    public mutating func add(_ answer: Answer) throws {
        let id = lexicon.number(of: answer.word)
        var card = id.flatMap { cards[$0] }
        if let old = card, answer.kind.skill != nil {
            let memory = FSRS(retention: settings.retention).review(old.memory, answer.grade, after: calendar.days(from: old.last, to: answer.date))
            card = Card(word: old.word, memory: memory, last: answer.date, due: calendar.day(FSRS(retention: settings.retention).interval(memory), after: answer.date), taught: old.taught)
        }
        try store.together {
            try store.add([answer])
            if let card { try store.save(card) }
        }
        if let id, let card { cards[id] = card }
        if let evidence = Self.evidence(answer, before: id.flatMap { records[$0] }, in: lexicon), id.map({ cards[$0] == nil }) ?? true {
            model.add(evidence)
            level = model.level()
        }
        keep(answer)
    }

    /// Notes that a lesson was read. The word returns tomorrow at the latest.
    public mutating func teach(_ id: WordID, at date: Date) throws {
        guard cards[id] == nil else { return }
        let scheduler = FSRS(retention: settings.retention), memory = scheduler.review(nil, .again, after: 0)
        let card = Card(word: lexicon.text(id), memory: memory, last: date, due: calendar.day(scheduler.interval(memory), after: date), taught: date)
        try store.save(card)
        cards[id] = card
    }

    public mutating func skip(_ id: WordID, _ skip: Bool) throws {
        try store.set(skip ? .skipped : nil, for: lexicon.text(id))
        if skip { skipped.insert(id) } else { skipped.remove(id) }
    }

    public mutating func change(_ settings: Settings) throws {
        try store.set(settings, for: "settings")
        self.settings = settings
    }

    /// Takes back the last "I know it" or "I don't know it" about a word.
    public mutating func takeBackClaim(_ id: WordID) throws {
        try store.removeClaims(of: lexicon.text(id))
        records[id] = nil
        for answer in try store.answers(of: lexicon.text(id)) { records[id, default: WordRecord()].add(answer, calendar: calendar) }
    }

    /// Keeps the numbers of today for the chart.
    public func note(_ now: Date) throws {
        let mastered = cards.keys.count { status(of: $0) == .mastered }
        try store.save(DayNote(day: calendar.startOfDay(for: now), known: level.known, low: level.low, high: level.high, mastered: mastered, learning: cards.count - mastered))
    }

    private mutating func keep(_ answer: Answer) {
        activeDays.insert(calendar.startOfDay(for: answer.date))
        pace.add(answer)
        guard let id = lexicon.number(of: answer.word) else { return }
        if answer.place == .assumedCheck { threshold.add(answer.isRight) }
        records[id, default: WordRecord()].add(answer, calendar: calendar)
    }

    /// What an answer says about the level: only the first claim and the first question about a word, before anything was taught.
    private static func evidence(_ answer: Answer, before record: WordRecord?, in lexicon: Lexicon) -> Evidence? {
        if answer.kind == .madeUp { return .madeUp(claimed: !answer.isRight) }
        guard let id = lexicon.number(of: answer.word) else { return nil }
        if answer.kind == .claim { return record == nil ? .claim(difficulty: lexicon.difficulty(id), field: lexicon.field(id), known: answer.isRight) : nil }
        guard answer.kind.skill == .meaning, record.map({ $0.right + $0.wrong == 0 && $0.claim != false }) ?? true else { return nil }
        return .question(difficulty: lexicon.difficulty(id), field: lexicon.field(id), right: answer.isRight, luck: answer.kind.luck, claimed: record?.claim == true)
    }
}
