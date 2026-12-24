import XCTest
@testable import LacunaKit

final class LexiconTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }

    func testTheWordsAreThere() {
        XCTAssertGreaterThan(lexicon.count, 150_000)
        XCTAssertEqual(lexicon.ids, 1...lexicon.count)
        XCTAssertFalse(lexicon.version.isEmpty)
        XCTAssertEqual(lexicon.counts.values.reduce(0) { $0 + $1.words }, lexicon.count)
        XCTAssertEqual(lexicon.counts.values.reduce(0) { $0 + $1.families }, Words.bank.total, "the level counts every set")
        XCTAssertGreaterThan(lexicon.counts[.core]?.families ?? 0, 50_000)
        XCTAssertGreaterThanOrEqual(lexicon.fields.count, 16)
    }

    func testAWord() {
        let word = lexicon.word(Words.id("obdurate"))
        XCTAssertEqual(word.text, "obdurate")
        XCTAssertEqual(word.tier, .core)
        XCTAssertTrue(word.isHead)
        XCTAssertFalse(word.isOffensive)
        XCTAssertFalse(word.isOldFashioned)
        XCTAssertGreaterThan(word.difficulty, lexicon.difficulty(Words.id("house")))
        XCTAssertLessThan(word.frequency, 4)
        XCTAssertTrue(word.sources.names.contains("Open English WordNet"))
        XCTAssertNotNil(word.pronunciation)
        XCTAssertNotNil(word.origin)
        XCTAssertEqual(lexicon.head(Words.id("obdurately")), word.id)
        XCTAssertEqual(lexicon.family(of: Words.id("obdurately")).first, word.id)
        XCTAssertTrue(lexicon.family(of: word.id).contains(Words.id("obdurately")))
        XCTAssertGreaterThan(lexicon.usefulness(Words.id("house")), lexicon.usefulness(word.id))
        XCTAssertNotNil(lexicon.oldEntry(of: word.id))
    }

    func testMeanings() throws {
        let senses = lexicon.senses(of: Words.id("glacier"))
        let sense = try XCTUnwrap(senses.first)
        XCTAssertEqual(sense.part, .noun)
        XCTAssertTrue(sense.definition.lowercased().contains("ice"), sense.definition)
        XCTAssertEqual(sense.origin, .wordNet)
        XCTAssertEqual(lexicon.definition(of: Words.id("glacier")), senses.first { $0.id == lexicon.testedSense(Words.id("glacier")) }?.definition)
        XCTAssertEqual(PartOfSpeech.noun.label, "noun")
        XCTAssertTrue(lexicon.senses(of: Words.id("thou")).contains { !$0.labels.isEmpty })
        XCTAssertEqual(Origin.allCases.map(\.label), ["Open English WordNet", "Wiktionary", "Webster's 1913", "Project Gutenberg"])
        // a long definition is cut at a pause for tests
        let long = lexicon.ids.lazy.prefix(4000).flatMap { self.lexicon.senses(of: $0) }.first { $0.brief != $0.definition }
        let cut = try XCTUnwrap(long)
        XCTAssertTrue(cut.brief.hasSuffix("…"))
        XCTAssertTrue(cut.definition.hasPrefix(cut.brief.dropLast()))
    }

    func testSentences() throws {
        let id = Words.id("glacier"), examples = lexicon.examples(of: id)
        let example = try XCTUnwrap(examples.first)
        XCTAssertEqual(example.before + example.spelled + example.after, example.text)
        XCTAssertEqual(lexicon.lookUp(example.spelled), id)
        XCTAssertEqual(lexicon.example(example.id), example)
        XCTAssertNil(lexicon.example(0))
        for wrong in lexicon.misuses(of: id) { XCTAssertNotEqual(wrong.word, id) }
        XCTAssertFalse(lexicon.misuses(of: id).isEmpty)
        XCTAssertTrue(lexicon.hasContext(id))
    }

    func testFormsAndSpellings() {
        XCTAssertEqual(lexicon.lookUp("ran"), Words.id("run"))
        XCTAssertEqual(lexicon.lookUp("Mice"), Words.id("mouse"))
        XCTAssertEqual(lexicon.words(spelled: "saw").prefix(2), [Words.id("saw"), Words.id("see")])
        XCTAssertNil(lexicon.lookUp("qwxz"))
        XCTAssertEqual(lexicon.spelling(of: Words.id("go"), as: .past), "went")
        XCTAssertEqual(lexicon.spelling(of: Words.id("go"), as: nil), "go")
        XCTAssertEqual(lexicon.spelling(of: Words.id("of"), as: .superlative), "of", "a form that does not exist")
        XCTAssertTrue(lexicon.forms(of: Words.id("color")).contains(WordForm(text: "colour", kind: .variant)))
        XCTAssertEqual(FormKind.allCases.map(\.label).count, Set(FormKind.allCases.map(\.label)).count)
    }

    func testPartsOfWords() throws {
        let part = try XCTUnwrap(lexicon.parts(of: Words.id("photograph")).first { $0.part.hasPrefix("photo") })
        XCTAssertEqual(part.meaning, "light")
        let words = lexicon.words(with: part, limit: 5)
        XCTAssertEqual(words.count, 5)
        XCTAssertTrue(words.allSatisfy { lexicon.text($0).contains("pho") && lexicon.isHead($0) })
        XCTAssertGreaterThan(lexicon.allParts().count, 400)
        XCTAssertEqual(WordPart(id: 1, part: "dom- (house)", kind: "root", language: "Latin", meaning: "house").spelling, "dom-")
        XCTAssertEqual(part.spelling, part.part)
    }

    func testPassages() throws {
        let number = try XCTUnwrap(lexicon.passages(near: 0, limit: 3).first)
        let passage = try XCTUnwrap(lexicon.passage(number))
        XCTAssertGreaterThanOrEqual(passage.gaps.count, 4)
        XCTAssertFalse(passage.credit.isEmpty)
        for gap in passage.gaps { XCTAssertTrue(lexicon.words(spelled: passage.text.slice(gap.range)).contains(gap.word)) }
        XCTAssertTrue(lexicon.passages(with: passage.gaps[0].word).contains(number))
        XCTAssertNil(lexicon.passage(0))
    }

    func testMadeUpWordsAreNotWords() {
        let words = lexicon.madeUpWords()
        XCTAssertGreaterThan(words.count, 150)
        for word in words { XCTAssertNil(lexicon.lookUp(word), word) }
    }

    func testEverySourceIsCredited() {
        let sources = lexicon.sources()
        XCTAssertGreaterThan(sources.count, 8)
        for source in sources {
            XCTAssertFalse(source.licence.isEmpty || source.credit.isEmpty || source.gives.isEmpty, source.name)
            XCTAssertTrue(source.home.hasPrefix("http"), source.name)
        }
    }

    func testSearch() {
        XCTAssertEqual(lexicon.search("ran").first, Words.id("run"))
        XCTAssertEqual(lexicon.search(" Obdur ").map(lexicon.text).prefix(1), ["obdurate"])
        XCTAssertEqual(lexicon.search("obdurate").first, Words.id("obdurate"))
        XCTAssertEqual(lexicon.search("s", limit: 25).count, 25)
        XCTAssertEqual(lexicon.search("  "), [])
        XCTAssertEqual(lexicon.search("qwxz"), [])
        XCTAssertFalse(lexicon.search("o’cl").isEmpty, "the apostrophe of the iOS keyboard")
        let start = Date()
        for query in ["a", "un", "pre", "electro", "zyg", "went"] { XCTAssertFalse(lexicon.search(query).isEmpty) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 6, 0.05)
    }

    func testFromAToZ() {
        let all = lexicon.alphabetical()
        XCTAssertEqual(all.count, lexicon.count)
        XCTAssertEqual(lexicon.letter(of: all[0]), "A")
        XCTAssertEqual(lexicon.letter(of: all.last!), "Z")
        XCTAssertEqual(Set(all.map(lexicon.letter)).count, 26)
    }

    func testListsOfWords() {
        XCTAssertEqual(Lexicon.numbers(in: Data([1, 0x80, 1, 0xC0, 0xA3, 9])), [1, 128, 152_000])
        XCTAssertEqual(Lexicon.numbers(in: Data()), [])
        XCTAssertEqual("añb".slice(1..<2), "ñ")
        XCTAssertEqual("ab".slice(1..<9), "b")
        XCTAssertEqual("ab".slice(5..<9), "")
    }

    func testAMissingFileIsReported() { XCTAssertThrowsError(try Lexicon(path: "/nowhere/lexicon.sqlite")) }
}
