import Foundation
import LacunaKit

// Prints questions to be read by a person:
//     swift run samples KIND [HOW MANY] [SEED]        such as: swift run samples fillTheGap 40 7
// Words are drawn evenly from the families of the Core and More sets.

let arguments = CommandLine.arguments.dropFirst().map { $0 }
let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Lacuna/Resources/lexicon.sqlite").standardized.path
let lexicon = try Lexicon(path: path)
let maker = QuestionMaker(lexicon)
var random = SeededGenerator(seed: UInt64(arguments.dropFirst(2).first ?? "") ?? 1)
let wanted = arguments.first ?? "meaning", count = Int(arguments.dropFirst().first ?? "") ?? 40
let words = WordPicker(lexicon, tiers: [.core, .more])

func show(_ prompt: Question.Prompt) -> String {
    switch prompt {
    case .word(let word, let part): "\(word.uppercased()) (\(part.label))"
    case .definition(let text, let part): "\(text) (\(part.label))"
    case .sentence(let before, let word, let after, let credit): "\(before)\(word.map { "[\($0)]" } ?? "_____")\(after)   — \(credit)"
    case .part(let part, let word, let language): "\(part) in \(word) (\(language))"
    case .none: ""
    }
}

for kind in Kind.allCases where "\(kind)" == wanted {
    var made = 0, tried = 0
    while made < count, tried < count * 200 {
        tried += 1
        guard let id = words.sample(1, &random).first, let question = maker.make(kind, for: id, &random) else { continue }
        made += 1
        print("\n\(made). \(lexicon.text(id))\(lexicon.tier(id) == .core ? "" : " (More)")")
        switch question.body {
        case .choice(let choice):
            print("   \(show(choice.prompt))")
            for (i, option) in choice.options.enumerated() { print("   \(i == choice.answer ? "✓" : " ") \(option.text)\(option.note.map { "   · \($0.prefix(70))" } ?? "")") }
        case .typed(let typed):
            print("   \(typed.definition) (\(typed.part.label)), \(typed.firstLetter)…, \(typed.length) letters; right: \(typed.accepted); also fit: \(typed.alsoFit)")
        case .passage(let passage):
            print("   " + passage.pieces.map { if case .text(let text) = $0 { text } else { "_____" } }.joined())
            print("   answers: \(passage.answers)\n   words: \(passage.bank)\n   — \(passage.credit)")
        }
    }
    print("\n\(made) of \(tried) words had a question of this kind")
}
