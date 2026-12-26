import XCTest
@testable import LacunaKit

/// Hiding what gives a word away.
final class MaskerTests: XCTestCase {
    private var masker: Masker { Masker(lexicon: Words.lexicon) }

    private func pieces(_ text: String, _ word: String) -> [String] { masker.pieces(in: text, givingAway: Words.id(word)).map(\.token.text) }

    func testWordsInAText() {
        XCTAssertEqual(Masker.tokens("The self-made man's café, 9 o’clock-").map(\.text), ["The", "self-made", "man's", "café", "o’clock"])
        XCTAssertEqual(Masker.tokens("né à").map(\.range), [0..<2, 3..<4])
        XCTAssertEqual(Masker.tokens(""), [])
        XCTAssertEqual(Masker.contentWords("The act of a big big Dog"), ["big", "dog"])
    }

    func testWhatGivesAWordAway() {
        XCTAssertEqual(pieces("A steep fall of the water of a river", "waterfall"), ["fall", "water"])
        XCTAssertEqual(pieces("Showing obduracy", "obdurate"), ["obduracy"], "a relative")
        XCTAssertEqual(pieces("Stubbornly persistent in wrongdoing", "obdurate"), [])
        XCTAssertEqual(pieces("A pot for tea", "teapot"), ["pot", "tea"], "short words count when they build the word")
        XCTAssertEqual(pieces("A gathering where art is shown", "party"), [], "but not when they only happen to be in it")
        XCTAssertEqual(pieces("They went away", "go"), ["went"], "a form that looks different")
        XCTAssertEqual(pieces("The act of improving yourself", "self-improvement"), ["improving"])
        XCTAssertEqual(pieces("One of the", "the"), ["the"], "the word itself, however small")
    }

    func testHiding() {
        let teapot = Words.id("teapot"), hidden = masker.hide(teapot, in: "A pot for making tea")
        XCTAssertEqual(hidden.text, "A ▢▢▢ for making ▢▢▢")
        XCTAssertEqual(hidden.count, 2)
        // "water" helps nobody when every option has it
        let others = ["watermill", "waterfowl", "watershed"].map { Words.id($0) }
        XCTAssertEqual(masker.hide(Words.id("waterfall"), in: "A steep fall of water", unlessIn: others).text, "A steep ▢▢▢ of water")
        XCTAssertEqual(masker.hide(only: Words.id("abate"), in: "The act of abating, or of one who abated").text, "The act of ▢▢▢, or of one who ▢▢▢")
        XCTAssertEqual(masker.hide(teapot, in: "Nothing here").count, 0)
    }

    func testWhetherEnoughIsLeft() {
        XCTAssertFalse(Masker.saysEnough(("The act of ▢▢▢", 1)))
        XCTAssertFalse(Masker.saysEnough(("In a ▢▢▢ manner", 1)))
        XCTAssertFalse(Masker.saysEnough(("A native or inhabitant of ▢▢▢", 1)), "it fits every country")
        XCTAssertTrue(Masker.saysEnough(("A ▢▢▢ that is used to mark a grave", 1)))
        XCTAssertFalse(Masker.saysEnough(("Transmission of ▢▢▢ by ▢▢▢ waves", 2)), "two words are not enough when two are hidden")
        XCTAssertTrue(Masker.saysEnough(("A yellow ▢▢▢ bird that builds hanging ▢▢▢ nests", 2)))
    }

    func testTheLongestSharedStart() {
        XCTAssertEqual(Masker.start(of: "improving", within: "self-improvement"), "improv")
        XCTAssertEqual(Masker.start(of: "abc", within: "xyz"), "")
        XCTAssertEqual(Masker.start(of: "", within: "xyz"), "")
    }
}
