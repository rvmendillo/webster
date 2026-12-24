import XCTest
@testable import LacunaKit

/// Every kind of question, made for thousands of words: one right answer, and nothing that gives it away.
final class QuestionTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }
    private var maker: QuestionMaker { Words.maker }
    private var masker: Masker { Masker(lexicon: lexicon) }

    /// Questions of one kind about words drawn at random from the whole dictionary, heads of families first.
    private func each(_ kind: Kind, _ wanted: Int = 5000, file: StaticString = #filePath, line: UInt = #line, _ check: (WordID, Question, Question.Choice) -> String?) {
        var random = SeededGenerator(seed: UInt64(kind.rawValue)), made = 0, faults: [String] = []
        for id in lexicon.ids.shuffled(using: &random) where made < wanted && lexicon.isHead(id) {
            guard let question = maker.make(kind, for: id, &random), case .choice(let choice) = question.body else { continue }
            made += 1
            var fault = check(id, question, choice)
            if question.word != id || question.kind != kind { fault = "wrong word or kind" }
            if !choice.options.indices.contains(choice.answer) { fault = "no answer" }
            if Set(choice.options.map { $0.text.lowercased() }).count != choice.options.count { fault = "two equal options" }
            if choice.options.contains(where: { $0.text.isEmpty }) { fault = "an empty option" }
            if let fault, faults.count < 12 { faults.append("\(lexicon.text(id)): \(fault): \(choice.options.map(\.text))") }
        }
        XCTAssertEqual(faults, [], file: file, line: line)
        print("QUESTIONS \(kind): \(made)")
        XCTAssertGreaterThanOrEqual(made, kind == .opposite ? 1000 : wanted, "\(kind)", file: file, line: line)
    }

    /// Words that a dictionary links to this one, in any meaning.
    private func linked(_ id: WordID, _ kind: Link.Kind) -> Set<WordID> { Set(lexicon.links(of: id).filter { $0.kind == kind }.map(\.other)) }

    private func related(_ a: WordID, _ b: WordID) -> Bool { lexicon.head(a) == lexicon.head(b) || linked(a, .synonym).contains(b) || linked(b, .synonym).contains(a) }

    /// Related, or both linked to the same third word.
    private func close(_ a: WordID, _ b: WordID) -> Bool {
        let (one, two) = (Set((linked(a, .synonym).union([a])).map(lexicon.head)), Set((linked(b, .synonym).union([b])).map(lexicon.head)))
        return !one.isDisjoint(with: two)
    }

    private func word(_ option: Question.Option) -> WordID { lexicon.number(of: option.text) ?? 0 }

    func testMeaning() {
        each(.meaning) { id, _, choice in
            guard case .word(let text, _) = choice.prompt, text == lexicon.text(id) else { return "the word is not shown" }
            let right = choice.options[choice.answer]
            if !masker.pieces(in: right.text, givingAway: id).isEmpty { return "the definition gives the word away" }
            if right.text.contains(Masker.mask), !choice.options.indices.contains(where: { $0 != choice.answer && choice.options[$0].text.contains(Masker.mask) }) { return "the mask is the answer" }
            for (i, option) in choice.options.enumerated() where i != choice.answer {
                guard let other = option.note.flatMap(lexicon.number) else { return "no word behind an option" }
                if related(id, other) { return "\(option.note ?? "") is related" }
                if !masker.pieces(in: option.text, givingAway: id).isEmpty { return "a wrong definition uses the word" }
            }
            return nil
        }
    }

    func testReverse() {
        each(.reverse) { id, _, choice in
            guard case .definition(let shown, _) = choice.prompt, choice.options[choice.answer].text == lexicon.text(id) else { return "the word is not the answer" }
            let spelled = choice.options.map { $0.text.lowercased() }
            for piece in masker.pieces(in: shown, givingAway: id) where !spelled.allSatisfy({ $0.contains(piece.shared) }) { return "“\(piece.token.text)” gives it away" }
            return choice.options.indices.contains { $0 != choice.answer && related(id, word(choice.options[$0])) } ? "a wrong word is related" : nil
        }
    }

    func testSynonym() {
        each(.synonym) { id, _, choice in
            let right = word(choice.options[choice.answer])
            if !linked(id, .synonym).contains(right) { return "not a synonym" }
            if lexicon.head(right) == lexicon.head(id) { return "a relative" }
            let wrong = choice.options.indices.filter { $0 != choice.answer }.map { word(choice.options[$0]) }
            return wrong.contains { related(id, $0) || close(right, $0) } ? "a wrong word means the same" : nil
        }
    }

    /// "Get" can mean "to begin", but that is not what it is asked for. "Start" is, so it comes first although "get" is the commoner word.
    func testSynonymsThatMeanItFirst() {
        var random = SeededGenerator(seed: 8)
        for (word, best) in [("begin", "start"), ("choose", "select"), ("answer", "reply"), ("battle", "conflict")] {
            guard case .choice(let choice) = maker.make(.synonym, for: Words.id(word), &random)?.body else { XCTFail(word); continue }
            XCTAssertEqual(choice.options[choice.answer].text, best, word)
        }
    }

    func testOpposite() {
        each(.opposite) { id, _, choice in
            let right = word(choice.options[choice.answer]), opposites = linked(id, .antonym)
            if !opposites.contains(right) { return "not an opposite" }
            let wrong = choice.options.indices.filter { $0 != choice.answer }.map { word(choice.options[$0]) }
            return wrong.contains { opposites.contains($0) || linked($0, .antonym).contains(id) || related(right, $0) } ? "a wrong word is an opposite too" : nil
        }
    }

    func testOddOneOut() {
        each(.oddOneOut) { id, _, choice in
            let odd = word(choice.options[choice.answer]), friends = choice.options.indices.filter { $0 != choice.answer }.map { word(choice.options[$0]) }
            if !friends.contains(id) || friends.count != 3 { return "the word itself is missing" }
            if friends.contains(where: { $0 != id && !related(id, $0) }) { return "a friend is not related" }
            return friends.contains { $0 == id ? related(odd, $0) : close(odd, $0) } ? "the odd one belongs" : nil
        }
    }

    func testWordParts() {
        each(.wordParts, 2000) { id, _, choice in
            guard case .part(let part, let text, let language) = choice.prompt, text == lexicon.text(id), !language.isEmpty else { return "no part" }
            let own = lexicon.parts(of: id), right = choice.options[choice.answer]
            if !own.contains(where: { $0.spelling == part && $0.meaning == right.text }) { return "the wrong meaning" }
            if !masker.pieces(in: right.text, givingAway: id).isEmpty { return "the meaning is in the word" }
            let known = Masker.contentWords(right.text)
            return choice.options.indices.contains { $0 != choice.answer && !Masker.contentWords(choice.options[$0].text).isDisjoint(with: known) } ? "two parts mean the same" : nil
        }
    }

    func testFillTheGap() {
        each(.fillTheGap) { id, _, choice in
            guard case .sentence(let before, nil, let after, let credit) = choice.prompt, !credit.isEmpty else { return "no sentence" }
            let right = choice.options[choice.answer].text
            if !lexicon.words(spelled: right).contains(where: { lexicon.head($0) == lexicon.head(id) }) { return "another word" }
            if !masker.pieces(in: before + " " + after, givingAway: id).isEmpty { return "the sentence gives the word away" }
            if before.lowercased().hasSuffix(" a ") || before.lowercased().hasSuffix(" an ") { return "the article gives the first letter away" }
            let wrong = choice.options.indices.filter { $0 != choice.answer }.compactMap { lexicon.lookUp(choice.options[$0].text) }
            return wrong.contains { related(id, $0) } ? "a wrong word is related" : nil
        }
    }

    func testWhichMeaning() {
        each(.whichMeaning) { id, _, choice in
            guard case .sentence(_, let marked?, _, _) = choice.prompt else { return "no sentence" }
            if !lexicon.words(spelled: marked).contains(where: { lexicon.head($0) == lexicon.head(id) }) { return "another word is marked" }
            let senses = lexicon.senses(of: id), clusters = choice.options.compactMap { option in senses.first { $0.brief == option.text }?.cluster }
            if clusters.count != choice.options.count || Set(clusters).count != clusters.count { return "two options mean nearly the same" }
            return choice.options.count < 3 ? "too few options" : nil
        }
    }

    func testRightUse() {
        each(.rightUse) { id, _, choice in
            guard choice.prompt == .none, choice.options.count >= 3 else { return "too few sentences" }
            let forms = Set([lexicon.text(id).lowercased()] + lexicon.forms(of: id).map { $0.text.lowercased() })
            for option in choice.options {
                guard let marked = option.marked, forms.contains(option.text.slice(marked).lowercased()) else { return "the word is not marked" }
            }
            return lexicon.examples(of: id).contains { $0.text == choice.options[choice.answer].text } ? nil : "not a sentence of this word"
        }
    }

    private func typed(_ kind: Kind, _ check: (WordID, Question.Typed) -> String?) {
        var random = SeededGenerator(seed: 5), made = 0, faults: [String] = []
        for id in lexicon.ids.shuffled(using: &random) where made < 5000 && lexicon.isHead(id) {
            guard case .typed(let task) = maker.make(kind, for: id, &random)?.body else { continue }
            made += 1
            var fault = check(id, task)
            if task.accepted.first != lexicon.text(id) || task.length != lexicon.text(id).count || !lexicon.text(id).hasPrefix(task.firstLetter) { fault = "wrong help" }
            if task.accepted.contains(where: { task.mark($0) != .right }) { fault = "the right spelling is refused" }
            if task.alsoFit.contains(where: { task.mark($0) == .wrong }) { fault = "a synonym is called wrong" }
            if let fault, faults.count < 12 { faults.append("\(lexicon.text(id)): \(fault): \(task.definition)") }
        }
        XCTAssertEqual(faults, [])
        XCTAssertEqual(made, 5000)
    }

    func testRecall() {
        typed(.recall) { id, task in
            if task.spoken != nil { return "it is spoken" }
            return masker.pieces(in: task.definition, givingAway: id).isEmpty ? nil : "the definition gives the word away"
        }
    }

    func testDictation() {
        typed(.dictation) { id, task in task.spoken == lexicon.text(id) ? nil : "another word is spoken" }
    }

    func testPassages() {
        var random = SeededGenerator(seed: 6), made = 0
        for number in lexicon.passages(near: 0, limit: 5000).shuffled(using: &random) {
            guard let passage = lexicon.passage(number) else { return XCTFail("\(number)") }
            guard let question = maker.passage(number, &random), case .passage(let task) = question.body else {
                XCTAssertLessThan(QuestionMaker.gaps(of: passage).count, 4, "\(number)")
                continue
            }
            made += 1
            XCTAssertGreaterThanOrEqual(task.answers.count, 4)
            XCTAssertEqual(task.words.count, task.answers.count)
            XCTAssertEqual(question.word, task.words[0])
            let shown = task.pieces.flatMap { piece -> [String] in if case .text(let text) = piece { Masker.tokens(text).map { $0.text.lowercased() } } else { [] } }
            XCTAssertTrue(Set(shown).isDisjoint(with: task.answers.map { $0.lowercased() }), "\(number): the text shows an answer")
            XCTAssertGreaterThan(task.bank.count, task.answers.count, "\(number): extra words")
            XCTAssertTrue(Set(task.answers).isSubset(of: task.bank))
            let whole = task.pieces.map { piece in if case .gap(let i) = piece { task.answers[i] } else if case .text(let text) = piece { text.replacing("a(n) ", with: "") } else { "" } }.joined()
            XCTAssertEqual(whole.filter(\.isLetter).count, passage.text.filter(\.isLetter).count, accuracy: 6 * task.answers.count)
        }
        XCTAssertGreaterThanOrEqual(made, 3900)
        let gap = lexicon.passage(1)!.gaps[0]
        XCTAssertNotNil(maker.make(.passage, for: gap.word, &random))
        XCTAssertNil(maker.passage(0, &random))
    }

    // MARK: every word can be learned

    /// A word that is studied must be askable. Most can be asked in two ways, which is what it takes to prove that they are known.
    func testEveryStudyWordCanBeAsked() {
        let kinds: [Kind] = [.meaning, .reverse, .synonym, .opposite, .oddOneOut, .fillTheGap, .rightUse]
        var random = SeededGenerator(seed: 7), asked = 0, one = 0, none: [String] = [], noContext: [String] = []
        for id in lexicon.ids.shuffled(using: &random).lazy.filter({ self.lexicon.isHead($0) && !self.lexicon.isOffensive($0) }).prefix(6000) {
            asked += 1
            let ways = kinds.filter { maker.make($0, for: id, &random) != nil }
            if ways.count == 1 { one += 1 }
            if ways.isEmpty { none.append(lexicon.text(id)) }
            if lexicon.hasContext(id) != [Kind.fillTheGap, .rightUse, .whichMeaning].contains(where: { maker.make($0, for: id, &random) != nil }) { noContext.append(lexicon.text(id)) }
            guard case .typed(let task) = maker.make(anyOf: [.recall], for: id, &random)?.body else { XCTFail("\(lexicon.text(id)) cannot be written"); continue }
            XCTAssertFalse(task.definition.isEmpty)
        }
        print("WAYS of \(asked): none \(none.count), one \(one)", none.prefix(40), "context", noContext.prefix(20))
        XCTAssertLessThanOrEqual(Double(none.count) / Double(asked), 0.015, "these are asked by writing them")
        XCTAssertLessThanOrEqual(Double(one) / Double(asked), 0.05)
        XCTAssertEqual(noContext, [])
    }

    /// The highest level needs proof of every word, so not one of the families may be impossible to ask. Not a sample: all of them.
    func testNotOneWordIsLeftOut() {
        let maker = Words.maker, lexicon = Words.lexicon, heads = lexicon.ids.filter { lexicon.isHead($0) }, part = 500
        XCTAssertEqual(heads.count, Words.bank.total)
        let missing = inParallel((heads.count + part - 1) / part) { n in
            heads[n * part..<min(heads.count, (n + 1) * part)].filter { id in
                var random = SeededGenerator(seed: UInt64(id))
                return maker.make(anyOf: [.recall], for: id, &random) == nil && maker.make(anyOf: LevelTest.kinds, for: id, &random) == nil
            }
        }.flatMap { $0 }
        XCTAssertEqual(missing.map(lexicon.text), [])
    }

    func testTheFirstKindThatWorks() {
        var random = SeededGenerator(seed: 1)
        let id = Words.id("obdurate")
        XCTAssertEqual(maker.make(anyOf: [.claim, .madeUp, .meaning, .reverse], for: id, &random)?.kind, .meaning)
        XCTAssertNil(maker.make(anyOf: [], for: id, &random))
        XCTAssertNil(maker.make(.claim, for: id, &random))
    }

    // MARK: small things

    func testArticlesDoNotGiveAnswersAway() {
        XCTAssertEqual(QuestionMaker.openArticle("He saw a "), "He saw a(n) ")
        XCTAssertEqual(QuestionMaker.openArticle("An "), "A(n) ")
        XCTAssertEqual(QuestionMaker.openArticle("the pasta "), "the pasta ", "not an article")
        XCTAssertEqual(QuestionMaker.openArticle(""), "")
        XCTAssertEqual(QuestionMaker.fixArticle("He saw a ", for: "otter"), "He saw an ")
        XCTAssertEqual(QuestionMaker.fixArticle("An ", for: "unicorn"), "A ")
        XCTAssertEqual(QuestionMaker.fixArticle("It was an ", for: "hour"), "It was an ")
        XCTAssertEqual(QuestionMaker.fixArticle("the ", for: "otter"), "the ")
        XCTAssertFalse(QuestionMaker.startsWithVowelSound("European"))
        XCTAssertTrue(QuestionMaker.startsWithVowelSound("unimportant"))
        XCTAssertFalse(QuestionMaker.startsWithVowelSound(""))
        XCTAssertEqual(QuestionMaker.match("otter", to: "Badger"), "Otter")
        XCTAssertEqual(QuestionMaker.match("otter", to: "badger"), "otter")
        XCTAssertEqual(QuestionMaker.match("otter", to: "A"), "otter")
        XCTAssertEqual(QuestionMaker.match("otter", to: ""), "otter")
    }

    func testSpellingsThatLookAlike() {
        XCTAssertTrue(QuestionMaker.looksAlike("pinkie", "pinky"))
        XCTAssertTrue(QuestionMaker.looksAlike("Noruz", "Nowruz"))
        XCTAssertFalse(QuestionMaker.looksAlike("cat", "dog"))
        XCTAssertFalse(QuestionMaker.looksAlike("stubborn", "obdurate"))
        XCTAssertEqual(QuestionMaker.distance(Array("kitten"), Array("sitting")), 3)
        XCTAssertEqual(QuestionMaker.distance([], Array("abc")), 3)
    }

    func testKinds() {
        for kind in Kind.allCases {
            XCTAssertFalse(kind.title.isEmpty)
            XCTAssertTrue(kind.luck > 0 && kind.luck < 0.5 && kind.slowAfter >= 20)
        }
        XCTAssertEqual(Set(Kind.words + Kind.context).count, 12)
        XCTAssertEqual(Kind.allCases.filter(\.isTyped), [.recall, .dictation])
        XCTAssertNil(Kind.wordParts.skill)
    }
}
