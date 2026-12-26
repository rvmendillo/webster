import Foundation

/// Everything a page about one word shows.
public struct WordPage: Equatable, Sendable, Identifiable {
    public struct Group: Equatable, Sendable, Identifiable {
        public let part: PartOfSpeech
        public let senses: [Sense]
        public var id: Int { part.rawValue }
    }

    public struct Part: Equatable, Sendable, Identifiable {
        public let part: WordPart
        /// Other words with this part.
        public let words: [WordID]
        public var id: Int { part.id }
    }

    public let word: Word
    public let groups: [Group]
    /// The meaning that tests ask for.
    public let tested: Sense?
    public let examples: [Example]
    public let synonyms: [WordID]
    public let opposites: [WordID]
    /// The other words of the family.
    public let family: [WordID]
    public let parts: [Part]
    public let forms: [WordForm]
    /// Webster's 1913.
    public let oldEntry: String?
    public var id: WordID { word.id }

    init(_ id: WordID, in lexicon: Lexicon) {
        word = lexicon.word(id)
        let senses = lexicon.senses(of: id), links = lexicon.links(of: id), head = lexicon.head(id)
        let tested = lexicon.testedSense(id).flatMap { ord in senses.first { $0.id == ord } }
        self.tested = tested
        var kinds: [PartOfSpeech] = []
        for sense in senses where !kinds.contains(sense.part) { kinds.append(sense.part) }
        groups = kinds.map { part in Group(part: part, senses: senses.filter { $0.part == part }) }
        // sentences for the tested meaning first, then those that show the meaning best
        examples = Array(lexicon.examples(of: id).sorted { ($0.sense == tested?.id ? 1 : 0, $0.fit) > ($1.sense == tested?.id ? 1 : 0, $1.fit) }.prefix(5))
        func others(_ kind: Link.Kind) -> [WordID] {
            var seen: Set<WordID> = [id]
            // those of the tested meaning first, the best known first
            return Array(links.filter { $0.kind == kind && !lexicon.isOffensive($0.other) }
                .sorted { ($0.sense == tested?.id ? 0 : 1, lexicon.difficulty($0.other), $0.other) < ($1.sense == tested?.id ? 0 : 1, lexicon.difficulty($1.other), $1.other) }
                .map(\.other).filter { seen.insert($0).inserted }.prefix(12))
        }
        synonyms = others(.synonym)
        opposites = others(.antonym)
        family = lexicon.family(of: id).filter { $0 != id }
        parts = lexicon.parts(of: id).map { part in Part(part: part, words: lexicon.words(with: part, limit: 8).filter { $0 != id && lexicon.head($0) != head }) }
        forms = lexicon.forms(of: id)
        oldEntry = lexicon.oldEntry(of: id)
    }
}

extension AppModel {
    public func page(_ id: WordID) -> WordPage { WordPage(id, in: lexicon) }
}

extension Learner {
    /// Where a word stands, and why, in a sentence or two.
    public func explanation(of id: WordID, _ now: Date) -> String {
        switch status(of: id) {
        case .new where isCertainGap(id), .checking where isCertainGap(id): return "You did not know it, so it is on your list and comes with a lesson."
        case .new where level.answers == 0: return "Take the Level test, and Lacuna will know whether to ask you this word."
        case .new: return "People at your level know it \(percent(belief(id))) of the time. It will be checked before it is taught."
        case .checking: return "One more right answer takes it off your list."
        case .assumed: return "At your level it is known \(percent(belief(id))) of the time. A few words like this are checked in every session."
        case .claimed: return "You said that you know it. A few words like this are checked in every session."
        case .known: return "You proved it with questions, with no lesson."
        case .learning, .mastered:
            guard let card = cards[id] else { return "" }
            let days = calendar.days(from: now, to: card.due), next = days <= 0 ? "today" : days == 1 ? "tomorrow" : "in \(count(days, "day"))"
            return status(of: id) == .mastered ? "Still right three weeks after you learned it. Next review \(next)." : "Next review \(next)."
        case .skipped: return "You left it out. It is not asked and does not count."
        }
    }
}
