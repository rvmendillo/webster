import Foundation

/// Makes questions from the word database. Every question has exactly one right answer and does not give it away;
/// when a word has no material for a kind, there is no question.
public struct QuestionMaker: Sendable {
    public let lexicon: Lexicon
    var masker: Masker { Masker(lexicon: lexicon) }
    static let optionCount = 4

    public init(_ lexicon: Lexicon) { self.lexicon = lexicon }

    public func make(_ kind: Kind, for id: WordID, _ random: inout some RandomNumberGenerator) -> Question? {
        let body: Question.Body? = switch kind {
        case .meaning: meaning(id, &random).map(Question.Body.choice)
        case .reverse: reverse(id, &random).map(Question.Body.choice)
        case .synonym: synonym(id, &random).map(Question.Body.choice)
        case .opposite: opposite(id, &random).map(Question.Body.choice)
        case .oddOneOut: oddOneOut(id, &random).map(Question.Body.choice)
        case .wordParts: wordParts(id, &random).map(Question.Body.choice)
        case .recall: typed(id, spoken: false, mustSayEnough: true).map(Question.Body.typed)
        case .dictation: typed(id, spoken: true, mustSayEnough: false).map(Question.Body.typed)
        case .fillTheGap: fillTheGap(id, &random).map(Question.Body.choice)
        case .whichMeaning: whichMeaning(id, &random).map(Question.Body.choice)
        case .rightUse: rightUse(id, &random).map(Question.Body.choice)
        case .passage: lexicon.passages(with: id).randomElement(using: &random).flatMap(lexicon.passage).flatMap { task($0, &random) }.map(Question.Body.passage)
        case .claim, .madeUp: nil
        }
        return body.map { Question(kind: kind, word: id, body: $0) }
    }

    /// The first of these kinds that the word has material for. When a word has to be written from a definition that hardly says
    /// anything without its relatives, only the word itself is hidden: "the act of abating" for "abatement".
    public func make(anyOf kinds: [Kind], for id: WordID, _ random: inout some RandomNumberGenerator) -> Question? {
        for kind in kinds { if let question = make(kind, for: id, &random) { return question } }
        return kinds.contains(.recall) ? typed(id, spoken: false, mustSayEnough: false).map { Question(kind: .recall, word: id, body: .typed($0)) } : nil
    }

    // MARK: words

    /// The meaning that is tested, as a test shows it.
    func tested(_ id: WordID) -> Sense? { lexicon.testedSense(id).flatMap { ord in lexicon.senses(of: id).first { $0.id == ord } } }

    /// The tested meaning with the word itself hidden, when enough is left to know it by.
    func clue(_ id: WordID) -> String? {
        guard let sense = tested(id) else { return nil }
        let shown = masker.hide(id, in: sense.brief)
        return shown.count == 0 || Masker.saysEnough(shown) ? shown.text : nil
    }

    /// Whether two words are relatives or share a synonym, so that one meaning could be taken for the other.
    func areClose(_ a: WordID, _ b: WordID) -> Bool { areRelated(a, b) }

    private func meaning(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        guard let sense = tested(id) else { return nil }
        let right = masker.hide(id, in: sense.brief)
        guard right.count == 0 || Masker.saysEnough(right) else { return nil }
        var wrong: [(option: Question.Option, isMasked: Bool)] = []
        for other in lexicon.wrongOptions(for: id) {
            guard let brief = tested(other)?.brief else { continue }
            // the other definition must not mention the word that is asked, or its own word
            let own = masker.hide(other, in: brief), shown = masker.hide(id, in: own.text)
            guard shown.count == 0, own.count == 0 || Masker.saysEnough(own), own.text != right.text, !wrong.contains(where: { $0.option.text == own.text }) else { continue }
            wrong.append((Question.Option(own.text, note: lexicon.text(other)), own.count > 0))
        }
        // when the right definition has a hidden word, so must another, or the mask itself is the answer
        let picked = pick(3, from: wrong, first: { right.count > 0 && $0.isMasked }, &random)
        guard picked.count == 3, right.count == 0 || picked.contains(where: \.isMasked) else { return nil }
        return choice(.word(lexicon.text(id), sense.part), right: Question.Option(right.text, note: lexicon.text(id)), wrong: picked.map(\.option), &random)
    }

    private func reverse(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        guard let sense = tested(id) else { return nil }
        let near = distinct(lexicon.wrongOptions(for: id), from: [id]).filter { masker.pieces(in: sense.brief, givingAway: $0).isEmpty || lexicon.giveaway(id) == .shared }
        let others = Array(near.prefix(6).shuffled(using: &random).prefix(3))
        guard others.count == 3 else { return nil }
        let shown = masker.hide(id, in: sense.brief, unlessIn: others)
        guard shown.count == 0 || Masker.saysEnough(shown) else { return nil }
        return choice(.definition(shown.text, sense.part), right: Question.Option(lexicon.text(id), note: sense.brief), wrong: others.map(wordOption), &random)
    }

    private func synonym(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        guard let sense = tested(id), let right = partners(of: id, .synonym, sense: sense.id).first else { return nil }
        let wrong = unrelated(to: id, and: [right]).prefix(6).shuffled(using: &random).prefix(3)
        guard wrong.count == 3 else { return nil }
        return choice(.word(lexicon.text(id), sense.part), right: Question.Option(lexicon.text(right), note: sense.brief), wrong: wrong.map(wordOption), &random)
    }

    private func opposite(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        guard let sense = tested(id), let right = partners(of: id, .antonym, sense: sense.id).first else { return nil }
        // one word with the same meaning is the trap for those who only see that two words belong together
        let opposites = Set(lexicon.links(of: id).filter { $0.kind == .antonym }.map(\.other))
        let trap = partners(of: id, .synonym, sense: sense.id).first { !areRelated($0, right) && !opposites.contains($0) }
        let others = lexicon.wrongOpposites(for: id).filter { trap.map(lexicon.head) != lexicon.head($0) && !areRelated($0, right) }
        let wrong = distinct((trap.map { [$0] } ?? []) + others.shuffled(using: &random), from: [id, right])
        guard wrong.count >= 3 else { return nil }
        return choice(.word(lexicon.text(id), sense.part), right: wordOption(right), wrong: wrong.prefix(3).map(wordOption), &random)
    }

    private func oddOneOut(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        guard let sense = tested(id) else { return nil }
        let friends = Array(partners(of: id, .synonym, sense: sense.id).prefix(2))
        guard friends.count == 2, let odd = unrelated(to: id, and: friends).prefix(5).randomElement(using: &random) else { return nil }
        return choice(.none, right: wordOption(odd), wrong: [id, friends[0], friends[1]].map(wordOption), &random)
    }

    private func wordParts(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        // "equ-, equal" in "equal" would ask nothing
        let parts = lexicon.parts(of: id).filter { masker.pieces(in: $0.meaning, givingAway: id).isEmpty }
        guard let part = parts.randomElement(using: &random) else { return nil }
        // "against" and "against, opposite" are the same answer, and so are "before" and "before"
        func words(_ part: WordPart) -> Set<String> { Set(Masker.tokens(part.meaning).map { $0.text.lowercased() }).subtracting(["a", "an", "the", "of", "to", "in", "and", "or"]) }
        let others = lexicon.allParts().filter { $0.kind == part.kind && $0.part != part.part && words($0).isDisjoint(with: words(part)) }
        var wrong: [WordPart] = []
        for other in others.shuffled(using: &random) where wrong.count < 3 && wrong.allSatisfy({ words($0).isDisjoint(with: words(other)) }) { wrong.append(other) }
        guard wrong.count == 3 else { return nil }
        return choice(.part(part.spelling, in: lexicon.text(id), language: part.language), right: Question.Option(part.meaning, note: part.spelling),
                      wrong: wrong.map { Question.Option($0.meaning, note: $0.spelling) }, &random)
    }

    private func typed(_ id: WordID, spoken: Bool, mustSayEnough: Bool) -> Question.Typed? {
        guard let sense = tested(id) else { return nil }
        var shown = masker.hide(id, in: sense.brief)
        let text = lexicon.text(id)
        if shown.count > 0, !Masker.saysEnough(shown) {
            guard !mustSayEnough else { return nil }
            shown = masker.hide(only: id, in: sense.brief)
        }
        let variants = lexicon.forms(of: id).filter { $0.kind == .variant }.map(\.text)
        return Question.Typed(definition: shown.text, part: sense.part, spoken: spoken ? text : nil, firstLetter: String(text.prefix(1)), length: text.count, accepted: [text] + variants,
                              alsoFit: lexicon.links(of: id).filter { $0.kind == .synonym && $0.sense == sense.id }.map { lexicon.text($0.other) }, note: sense.definition)
    }

    /// Synonyms or opposites of the tested meaning that are not relatives and do not look like the word. First come those that
    /// have this meaning themselves when they are tested ("gas" can mean "to boast", but that is not what it is asked for), then the best known.
    private func partners(of id: WordID, _ kind: Link.Kind, sense: Int) -> [WordID] {
        let head = lexicon.head(id)
        var seen: Set<WordID> = [head]
        func isMutual(_ other: WordID) -> Bool {
            let test = lexicon.testedSense(other)
            return lexicon.links(of: other).contains { $0.kind == kind && $0.other == id && $0.sense == test }
        }
        return lexicon.links(of: id).filter { $0.kind == kind && $0.sense == sense && !lexicon.isOffensive($0.other) }.map(\.other)
            .map { ($0, isMutual($0) ? 0 : 1) }
            .sorted { ($0.1, lexicon.difficulty($0.0), $0.0) < ($1.1, lexicon.difficulty($1.0), $1.0) }.map(\.0)
            .filter { other in
                seen.insert(lexicon.head(other)).inserted && masker.pieces(in: lexicon.text(other), givingAway: id).isEmpty && masker.pieces(in: lexicon.text(id), givingAway: other).isEmpty
                    && (kind == .antonym || !Self.looksAlike(lexicon.text(other), lexicon.text(id)))
            }
    }

    /// Two spellings of nearly the same word: "pinkie" and "pinky".
    static func looksAlike(_ a: String, _ b: String) -> Bool {
        let shorter = min(a.count, b.count)
        return distance(Array(a.lowercased()), Array(b.lowercased())) <= (shorter < 5 ? 1 : max(2, shorter / 4))
    }

    /// How many letters have to be changed, added or left out.
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in a.indices {
            var corner = row[0]
            row[0] = i + 1
            for j in b.indices { (corner, row[j + 1]) = (row[j + 1], min(row[j] + 1, row[j + 1] + 1, corner + (a[i] == b[j] ? 0 : 1))) }
        }
        return row[b.count]
    }

    /// Wrong options that have nothing to do with these other words either.
    private func unrelated(to id: WordID, and others: [WordID]) -> [WordID] {
        distinct(lexicon.wrongOptions(for: id), from: [id] + others).filter { option in others.allSatisfy { !areRelated(option, $0) } }
    }

    /// Two words of one family, words that a dictionary links as synonyms, whichever of the two entries says so, or words that share a synonym.
    private func areRelated(_ a: WordID, _ b: WordID) -> Bool {
        func links(_ x: WordID) -> Set<WordID> { Set(lexicon.links(of: x).filter { $0.kind == .synonym }.map { lexicon.head($0.other) }) }
        let (one, two) = (links(a).union([lexicon.head(a)]), links(b).union([lexicon.head(b)]))
        return !one.isDisjoint(with: two)
    }

    /// Without words that are spelled like another one but for a capital: "Saturn" and "saturn".
    private func distinct(_ ids: [WordID], from others: [WordID]) -> [WordID] {
        var seen = Set(others.map { lexicon.text($0).lowercased() })
        return ids.filter { seen.insert(lexicon.text($0).lowercased()).inserted }
    }

    private func wordOption(_ id: WordID) -> Question.Option { Question.Option(lexicon.text(id), note: tested(id)?.brief) }

    // MARK: context

    private func fillTheGap(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        let all = lexicon.examples(of: id).filter { $0.wrong.count >= 3 }
        // a relative elsewhere in the sentence gives the gap away
        let clean = all.filter { masker.pieces(in: $0.before + " " + $0.after, givingAway: id).isEmpty }, usable = clean.isEmpty ? all : clean
        // sentences of the tested meaning first, then those that point at the meaning best
        let test = lexicon.testedSense(id)
        let best = usable.sorted { ($0.sense == test ? 1 : 0, $0.fit) > ($1.sense == test ? 1 : 0, $1.fit) }.prefix(3)
        guard let example = best.randomElement(using: &random) else { return nil }
        let wrong = example.wrong.shuffled(using: &random).prefix(3).map { other in
            Question.Option(Self.match(lexicon.spelling(of: other, as: example.form), to: example.spelled), note: tested(other)?.brief)
        }
        guard Set(wrong.map { $0.text.lowercased() } + [example.spelled.lowercased()]).count == 4 else { return nil }
        return choice(.sentence(before: Self.openArticle(example.before), word: nil, after: example.after, credit: credit(example)),
                      right: Question.Option(example.spelled, note: tested(id)?.brief), wrong: Array(wrong), &random)
    }

    /// A short sentence that shows a word in use, for the Level test: of the tested meaning first, then the one that points at the meaning best.
    public func sentence(for id: WordID) -> LevelTest.Sentence? {
        let short = lexicon.examples(of: id).filter { 25...110 ~= $0.text.unicodeScalars.count && $0.form != .variant && Masker.tokens($0.text).count >= 5 }
            .filter { Self.isUse($0, of: lexicon.text(id)) }
        let test = lexicon.testedSense(id)
        // the dictionary says for few sentences which meaning they show; one of another meaning is worse than one that does not say
        func rank(_ e: Example) -> Int { e.sense == nil ? 1 : e.sense == test ? 2 : 0 }
        // a capital at the start can hide a name: "Melik pitched a tent"
        func isSmall(_ e: Example) -> Int { e.spelled.first?.isUppercase == true ? 0 : 1 }
        return short.max { (rank($0), isSmall($0), $0.fit, $1.id) < (rank($1), isSmall($1), $1.fit, $0.id) }.map { best in
            let isPlain = best.form == nil && best.spelled.allSatisfy { $0.isLowercase || $0 == "-" }
            return LevelTest.Sentence(before: best.before, word: best.spelled, after: best.after, credit: credit(best), plain: isPlain ? tested(id)?.part : nil)
        }
    }

    /// Whether a sentence uses its word. "HOCUS. To cheat", "jumbies, or evil spirits" and "this is called etiolation" explain it, and in "Mr. Therian Bostwick" it is a name.
    static func isUse(_ example: Example, of word: String) -> Bool {
        let (spelled, after) = (example.spelled, example.after.trimmingCharacters(in: CharacterSet(charactersIn: "\"”’'"))), before = example.before.trimmingCharacters(in: CharacterSet(charactersIn: " \"“‘'[("))
        if [", or ", ",\" or ", ",” or ", ", or, ", ", that is", " ("].contains(where: after.hasPrefix) { return false }
        if [", or", " called", " called a", " called an", " called the", " known as", " known as a", " known as an", " known as the"].contains(where: before.hasSuffix) { return false }
        guard spelled != word, spelled.first?.isUppercase == true, word.first?.isLowercase == true else { return true }
        return spelled != spelled.uppercased() && (before.last.map { ".!?:;—/".contains($0) && !["Mr.", "Mrs.", "Dr.", "St."].contains(where: before.hasSuffix) } ?? true)
    }

    private func whichMeaning(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        let senses = lexicon.senses(of: id), test = lexicon.testedSense(id)
        // only sentences that a dictionary gave for one meaning; the meaning that is studied first
        let attached = lexicon.examples(of: id).filter { $0.sense != nil && $0.form != .variant }
        let tested = attached.filter { $0.sense == test }
        guard let example = (tested.isEmpty ? attached : tested).randomElement(using: &random), let sense = senses.first(where: { $0.id == example.sense }) else { return nil }
        var clusters: Set<Int> = [sense.cluster], wrong: [Sense] = []
        for other in senses.sorted(by: { ($0.part == sense.part ? 0 : 1, $0.id) < ($1.part == sense.part ? 0 : 1, $1.id) }) where clusters.insert(other.cluster).inserted { wrong.append(other) }
        guard wrong.count >= 2 else { return nil }
        return choice(.sentence(before: example.before, word: example.spelled, after: example.after, credit: credit(example)), right: Question.Option(sense.brief, note: sense.part.label),
                      wrong: wrong.prefix(3).map { Question.Option($0.brief, note: $0.part.label) }, &random)
    }

    private func rightUse(_ id: WordID, _ random: inout some RandomNumberGenerator) -> Question.Choice? {
        let own = lexicon.examples(of: id).filter { $0.fit >= 0.1 && $0.form != .variant && $0.text.unicodeScalars.count <= 170 && Masker.tokens($0.text).count >= 6 }
        let test = lexicon.testedSense(id)
        guard let right = own.sorted(by: { ($0.sense == test ? 1 : 0, $0.fit) > ($1.sense == test ? 1 : 0, $1.fit) }).prefix(2).randomElement(using: &random) else { return nil }
        let wrong = lexicon.misuses(of: id).shuffled(using: &random).prefix(3).map { example -> Question.Option in
            let word = Self.match(lexicon.spelling(of: id, as: example.form), to: example.spelled), before = Self.fixArticle(example.before, for: word)
            let start = before.unicodeScalars.count
            return Question.Option(before + word + example.after, note: "Written for “\(example.spelled)”", marked: start..<start + word.unicodeScalars.count)
        }
        guard wrong.count >= 2 else { return nil }
        return choice(.none, right: Question.Option(right.text, note: credit(right), marked: right.range), wrong: wrong, &random)
    }

    public func passage(_ number: Int, _ random: inout some RandomNumberGenerator) -> Question? {
        lexicon.passage(number).flatMap { task($0, &random) }.map { Question(kind: .passage, word: $0.words[0], body: .passage($0)) }
    }

    /// The gaps to fill. A word that also stands somewhere else in the passage can be read off the page, so it gets no gap.
    static func gaps(of passage: Passage) -> [Passage.Gap] {
        let starts = Set(passage.gaps.map(\.range.lowerBound))
        let shown = Set(Masker.tokens(passage.text).filter { !starts.contains($0.range.lowerBound) }.map { $0.text.lowercased() })
        return passage.gaps.filter { !shown.contains(passage.text.slice($0.range).lowercased()) }
    }

    private func task(_ passage: Passage, _ random: inout some RandomNumberGenerator) -> Question.PassageTask? {
        let gaps = Self.gaps(of: passage)
        guard gaps.count >= 4 else { return nil }
        var pieces: [Question.PassageTask.Piece] = [], end = 0
        for (i, gap) in gaps.enumerated() {
            pieces += [.text(Self.openArticle(passage.text.slice(end..<gap.range.lowerBound))), .gap(i)]
            end = gap.range.upperBound
        }
        pieces.append(.text(passage.text.slice(end..<passage.text.unicodeScalars.count)))
        let answers = gaps.map { passage.text.slice($0.range) }
        // two extra words, each a wrong option of one of the answers, in the same form
        var extra: [String] = []
        for gap in gaps.shuffled(using: &random) where extra.count < 2 {
            let other = lexicon.wrongOptions(for: gap.word).shuffled(using: &random).map { lexicon.spelling(of: $0, as: gap.form) }
            if let word = other.first(where: { !answers.contains($0) && !extra.contains($0) }) { extra.append(word) }
        }
        return Question.PassageTask(pieces: pieces, answers: answers, words: gaps.map(\.word), bank: (answers + extra).sorted { $0.lowercased() < $1.lowercased() }, credit: passage.credit)
    }

    private func credit(_ example: Example) -> String { example.credit ?? example.origin.label }

    // MARK: pieces

    private func choice(_ prompt: Question.Prompt, right: Question.Option, wrong: [Question.Option], _ random: inout some RandomNumberGenerator) -> Question.Choice {
        var options = wrong.shuffled(using: &random)
        let place = Int.random(in: 0...options.count, using: &random)
        options.insert(right, at: place)
        return Question.Choice(prompt: prompt, options: options, answer: place)
    }

    /// Takes some of the first six, those that `first` wants before the others.
    private func pick<T>(_ count: Int, from all: [T], first: (T) -> Bool, _ random: inout some RandomNumberGenerator) -> [T] {
        let wanted = all.filter(first), rest = all.filter { !first($0) }
        return Array((wanted.prefix(6).shuffled(using: &random) + rest.prefix(6).shuffled(using: &random)).prefix(count))
    }

    /// Gives a word the capital of the word it replaces.
    static func match(_ word: String, to model: String) -> String {
        guard let first = model.first, first.isUppercase, model.dropFirst().contains(where: \.isLowercase) else { return word }
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// "a" and "an" before a gap would give the first letter away.
    static func openArticle(_ before: String) -> String {
        for article in ["a ", "an "] where before.lowercased().hasSuffix(article) {
            let start = before.dropLast(article.count)
            if start.last?.isLetter != true { return start + (before.dropFirst(start.count).first == "A" ? "A(n) " : "a(n) ") }
        }
        return before
    }

    /// Makes "a" and "an" fit the word that follows.
    static func fixArticle(_ before: String, for word: String) -> String {
        for article in ["a ", "an "] where before.lowercased().hasSuffix(article) {
            let start = before.dropLast(article.count)
            if start.last?.isLetter != true { return start + (before.dropFirst(start.count).first == "A" ? "A" : "a") + (startsWithVowelSound(word) ? "n " : " ") }
        }
        return before
    }

    static func startsWithVowelSound(_ word: String) -> Bool {
        let low = word.lowercased()
        if ["hour", "honest", "honor", "honour", "heir"].contains(where: low.hasPrefix) { return true }
        if ["uni", "use", "usa", "usu", "eu", "ew", "one", "once", "ute", "uti", "ub"].contains(where: low.hasPrefix) && !low.hasPrefix("unin") && !low.hasPrefix("unim") { return false }
        return low.first.map { "aeiou".contains($0) } ?? false
    }
}
