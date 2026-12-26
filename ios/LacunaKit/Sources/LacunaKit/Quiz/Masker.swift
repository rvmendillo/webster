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

    /// Words that only say how a definition is built: "in a polygonal manner", "the extent to which something is tunable" (FRAME in data/lexicon/text.py).
    static let frame = Set("""
    manner fashion way ways synonym extent degree able capable again anew back related relate relates concerning concerned regarding belonging \
    derived formed consisting composed containing contained involving involved used befitting fitting suitable fit instance example property characteristics characterized \
    characterised features feature like similar resembles resemble respect resulting results tending tendency liable having full lacking free number two both either \
    present past participle plural forms fact practice study engaged person's one's someone's something's thing's alternative variant spelling rare obsolete archaic \
    capacity ability power nature kinds sorts types member members especially typically chiefly generally often sometimes specifically
    """.split(separator: " ").map(String.init))

    /// "A native or inhabitant of ▢▢▢" fits every country.
    static let people = Set("native natives inhabitant inhabitants resident residents citizen citizens".split(separator: " ").map(String.init))

    let lexicon: Lexicon

    struct Token: Equatable {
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

    /// Whether enough is left of a text to answer a question about it: two words that say something for each hidden one.
    /// "Transmission of ▢▢▢ by ▢▢▢ waves" says too little.
    static func saysEnough(_ shown: (text: String, count: Int)) -> Bool {
        contentWords(shown.text).subtracting(frame).subtracting(people).count >= 2 * max(1, shown.count)
    }

    /// The words of a text that give `id` away, each with the piece of spelling it shares with the word.
    func pieces(in text: String, givingAway id: WordID) -> [(token: Token, shared: String)] {
        let low = lexicon.text(id).lowercased(), head = lexicon.head(id)
        return Self.tokens(text).compactMap { token in piece(token.text.lowercased(), low, head).map { (token, $0) } }
    }

    private func piece(_ token: String, _ low: String, _ head: WordID) -> String? {
        if Self.stop.contains(token), token != low { return nil }
        if let found = shared(token, low) { return found }
        // a relative may look different: "went" for "go"
        let bases = lexicon.words(spelled: token)
        return bases.lazy.compactMap { shared(lexicon.text($0).lowercased(), low) }.first ?? (bases.contains { lexicon.head($0) == head } ? token : nil)
    }

    private func shared(_ token: String, _ low: String) -> String? {
        if token.count >= 4, low.contains(token) { return token }
        if low.count >= 4, token.contains(low) { return low }
        if token.count == 3 { // "tea" and "pot" in "teapot", but not "art" in "party"
            if low.hasPrefix(token) && isWord(low.dropFirst(3).drop { $0 == "-" }) || low.hasSuffix(token) && isWord(Substring(low.dropLast(3).replacing(/-+$/, with: ""))) { return token }
        }
        let parts = low.split(separator: "-").map(String.init)
        for part in [low] + (parts.count > 1 ? parts : []) { // "improving" and "self-improvement", "Christianity" and "dechristianize"
            let one = Self.start(of: token, within: part), other = Self.start(of: part, within: token), longest = other.count > one.count ? other : one
            if longest.count >= 5, Double(longest.count) >= 0.65 * Double(min(token.count, part.count)) { return longest }
        }
        return token.split { $0 == "-" || $0 == "'" || $0 == "’" }.map(String.init).filter { $0.count >= 4 && !Self.stop.contains($0) && low.contains($0) }.max { $0.count < $1.count }
    }

    private func isWord(_ text: Substring) -> Bool { lexicon.number(of: String(text)) != nil }

    /// The longest start of `a` that is found anywhere in `b`.
    static func start(of a: String, within b: String) -> String {
        let (x, y) = (Array(a.utf8), Array(b.utf8))
        var longest = 0
        for i in y.indices {
            var k = 0
            while k < x.count, i + k < y.count, x[k] == y[i + k] { k += 1 }
            longest = max(longest, k)
        }
        return String(decoding: x[..<longest], as: UTF8.self)
    }

    /// The text with every giveaway hidden, except pieces that help nobody because each of `others` is spelled with them.
    func hide(_ id: WordID, in text: String, unlessIn others: [WordID] = []) -> (text: String, count: Int) {
        let spelled = others.map { lexicon.text($0).lowercased() }
        return Self.hide(pieces(in: text, givingAway: id).filter { piece in spelled.isEmpty || !spelled.allSatisfy { $0.contains(piece.shared) } }.map(\.token), in: text)
    }

    /// The text with only the word itself hidden, in any of its forms.
    func hide(only id: WordID, in text: String) -> (text: String, count: Int) {
        Self.hide(Self.tokens(text).filter { lexicon.words(spelled: $0.text).contains(id) }, in: text)
    }

    private static func hide(_ tokens: [Token], in text: String) -> (text: String, count: Int) {
        var out = text.unicodeScalars
        for token in tokens.reversed() {
            let start = out.index(out.startIndex, offsetBy: token.range.lowerBound)
            out.replaceSubrange(start..<out.index(start, offsetBy: token.range.count), with: mask.unicodeScalars)
        }
        return (String(out), tokens.count)
    }
}
