import Foundation

/// Hides the words in a text that would give an answer away: the word itself, its relatives, and parts of it.
/// The same rules chose the wrong options when the database was built (data/lexicon/options.py, own_pieces).
struct Masker {
    static let mask = "▢▢▢"
    static let stop = Set("""
    a an the of to in on at by for from with without and or nor but as is are was were be been being am do does did done \
    has have had having it its this that these those he she they them his her their one ones who whom whose which what when where why how \
    not no than then so such any all some each every other another same own very more most much many few less least into onto upon over under \
    out up down off about above below between among through during before after again against if because while until although though can could \
    may might must shall should will would used use using usually often especially esp etc eg ie cf something someone somebody anything \
    person thing things kind sort type form make made makes making cause causing caused act action state quality condition process result \
    part relating pertaining characterized characteristic resembling having found given known called see also you your we our us i me my
    """.split(separator: " ").map(String.init))

    let lexicon: Lexicon

    struct Token {
        let text: String
        /// Counted in Unicode scalars, like every place in the database.
        let range: Range<Int>
    }

    /// Words of letters, with hyphens and apostrophes inside.
    static func tokens(_ text: String) -> [Token] {
        var out: [Token] = [], word = String.UnicodeScalarView(), start = 0
        let scalars = Array(text.unicodeScalars)
        func isLetter(_ i: Int) -> Bool { i < scalars.count && scalars[i].properties.isAlphabetic }
        for i in 0...scalars.count {
            let joins = i < scalars.count && (scalars[i] == "-" || scalars[i] == "'" || scalars[i] == "’") && !word.isEmpty && isLetter(i + 1)
            if isLetter(i) || joins {
                if word.isEmpty { start = i }
                word.append(scalars[i])
            } else if !word.isEmpty {
                out.append(Token(text: String(word), range: start..<i))
                word = .init()
            }
        }
        return out
    }

    static func contentWords(_ text: String) -> Set<String> {
        Set(tokens(text).map { $0.text.lowercased() }.filter { $0.count > 1 && !stop.contains($0) })
    }

    /// The words of a text that give `id` away.
    func pieces(in text: String, givingAway id: WordID) -> [Token] {
        let low = lexicon.text(id).lowercased(), head = lexicon.head(id)
        return Self.tokens(text).filter { gives($0.text.lowercased(), low: low, head: head) }
    }

    private func gives(_ token: String, low: String, head: WordID) -> Bool {
        if token == low { return true }
        if Self.stop.contains(token) { return false }
        if let id = lexicon.lookUp(token), lexicon.head(id) == head { return true }
        if token.count >= 4, low.contains(token) || low.count >= 4 && token.contains(low) { return true }
        if token.count == 3 {
            let rest = low.hasPrefix(token) ? low.dropFirst(3).drop { $0 == "-" } : low.hasSuffix(token) ? low.dropLast(3) : ""
            if !rest.isEmpty, lexicon.number(of: rest.hasSuffix("-") ? String(rest.dropLast()) : String(rest)) != nil { return true }
        }
        let shared = low.commonPrefix(with: token).count
        if shared >= 5, Double(shared) >= 0.65 * Double(min(low.count, token.count)) { return true }
        return token.split { $0 == "-" || $0 == "'" || $0 == "’" }.contains { $0.count >= 4 && !Self.stop.contains(String($0)) && low.contains($0) }
    }

    /// The text with every giveaway hidden, except pieces that help nobody because each of `others` is spelled with them.
    func hide(_ id: WordID, in text: String, unlessIn others: [WordID] = []) -> (text: String, count: Int) {
        let found = pieces(in: text, givingAway: id).filter { token in
            let low = token.text.lowercased()
            return others.isEmpty || !others.allSatisfy { lexicon.text($0).lowercased().contains(low) }
        }
        var out = text.unicodeScalars
        for token in found.reversed() {
            let start = out.index(out.startIndex, offsetBy: token.range.lowerBound)
            out.replaceSubrange(start..<out.index(start, offsetBy: token.range.count), with: Self.mask.unicodeScalars)
        }
        return (String(out), found.count)
    }

    /// Whether enough is left of a text to answer a question about it.
    static func saysEnough(_ text: String) -> Bool { contentWords(text).count >= 3 }
}
