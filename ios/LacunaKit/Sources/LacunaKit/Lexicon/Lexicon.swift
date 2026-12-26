import Foundation

/// The word database. What every screen needs for every word is held in memory; the rest is read when asked for.
public final class Lexicon: Sendable {
    public struct Counts: Equatable, Sendable {
        public let words: Int
        public let families: Int
    }

    public let version: String
    public let counts: [Tier: Counts]
    public let fields: [String]
    /// The labels a meaning may carry, such as "archaic". Each is a bit in the meaning's `labels`.
    let labels: [String]
    /// The number of words. They are numbered from 1 to this.
    public let count: Int

    let database: Database
    // One entry per word; index 0 is not used, so that a word's number is its index.
    let texts: [String]
    let heads: [Int32]
    let tiers: [UInt8]
    let flags: [UInt8]
    let fieldOf: [UInt8]
    let frequencies: [Int16]
    let difficulties: [Float]
    private let useful: [Int16]
    private let levels: [UInt8]
    private let tested: [Int8]
    private let leaks: [UInt8]
    private let numbers: [String: Int32]

    private enum Flag { static let offensive: UInt8 = 1, knownField: UInt8 = 2, oldFashioned: UInt8 = 4, context: UInt8 = 8 }

    public init(path: String) throws {
        let database = try Database(path: path, mode: .readOnly)
        let meta = Dictionary(uniqueKeysWithValues: try database.rows("SELECT key, value FROM meta") { ($0.text(0), $0.text(1)) })
        let count = Int(meta["words"] ?? "") ?? 0
        var texts = [""], heads: [Int32] = [0], tiers: [UInt8] = [0], flags: [UInt8] = [0], fields: [UInt8] = [0]
        var frequencies: [Int16] = [0], difficulties: [Float] = [0], tested: [Int8] = [-1], leaks: [UInt8] = [0], useful: [Int16] = [0], levels: [UInt8] = [0]
        var numbers: [String: Int32] = Dictionary(minimumCapacity: count)
        _ = try database.rows("SELECT text, head, tier, flags, field, zipf, difficulty, test, leaks, useful, cefr FROM word ORDER BY id") { row in
            numbers[row.text(0)] = Int32(texts.count)
            texts.append(row.text(0))
            heads.append(Int32(row.int(1)))
            tiers.append(UInt8(row.int(2)))
            flags.append(UInt8(row.int(3)))
            fields.append(UInt8(row.int(4)))
            frequencies.append(Int16(row.int(5)))
            difficulties.append(Float(row.int(6)) / 100)
            tested.append(row.isNull(7) ? -1 : Int8(row.int(7)))
            leaks.append(UInt8(row.int(8)))
            useful.append(Int16(row.int(9)))
            levels.append(UInt8(row.int(10)))
        }
        self.database = database
        self.version = meta["version"] ?? ""
        self.count = texts.count - 1
        self.fields = try database.rows("SELECT name FROM field ORDER BY id") { $0.text(0) }
        self.labels = try database.rows("SELECT name FROM label ORDER BY id") { $0.text(0) }
        self.counts = Dictionary(uniqueKeysWithValues: zip(Tier.allCases, ["core", "more", "old"]).map {
            ($0, Counts(words: Int(meta["\($1)_words"] ?? "") ?? 0, families: Int(meta["\($1)_families"] ?? "") ?? 0))
        })
        (self.texts, self.heads, self.tiers, self.flags, self.fieldOf) = (texts, heads, tiers, flags, fields)
        (self.frequencies, self.difficulties, self.tested, self.leaks, self.numbers) = (frequencies, difficulties, tested, leaks, numbers)
        (self.useful, self.levels) = (useful, levels)
    }

    // MARK: every word, from memory

    public func text(_ id: WordID) -> String { texts[id] }
    public func head(_ id: WordID) -> WordID { WordID(heads[id]) }
    public func isHead(_ id: WordID) -> Bool { heads[id] == Int32(id) }
    public func tier(_ id: WordID) -> Tier { Tier(rawValue: Int(tiers[id])) ?? .old }
    public func field(_ id: WordID) -> Int { Int(fieldOf[id]) }
    public func hasKnownField(_ id: WordID) -> Bool { flags[id] & Flag.knownField != 0 }
    public func isOffensive(_ id: WordID) -> Bool { flags[id] & Flag.offensive != 0 }
    public func frequency(_ id: WordID) -> Double { Double(frequencies[id]) / 100 }
    public func difficulty(_ id: WordID) -> Double { Double(difficulties[id]) }
    public func testedSense(_ id: WordID) -> Int? { tested[id] < 0 ? nil : Int(tested[id]) }
    public func giveaway(_ id: WordID) -> Giveaway { Giveaway(rawValue: Int(leaks[id])) ?? .none }
    /// A sentence of this word can be asked.
    public func hasContext(_ id: WordID) -> Bool { flags[id] & Flag.context != 0 }
    public var ids: ClosedRange<WordID> { 1...max(1, count) }

    /// What to learn first: words by how often they are met; words too rare to count by how many people know them. On the scale of the frequency.
    func usefulness(_ id: WordID) -> Double { Double(useful[id]) / 100 }

    /// The level of the Common European Framework at which the word is learned, for the words of the open graded lists.
    public func cefr(_ id: WordID) -> CEFR? { CEFR(rawValue: Int(levels[id])) }

    /// The first letter, without accents, as a capital: "élan" is under E.
    public func letter(of id: WordID) -> String {
        String(text(id).folding(options: .diacriticInsensitive, locale: nil).uppercased().first { $0.isLetter } ?? "?")
    }

    /// The number of a word spelled exactly like this.
    public func number(of text: String) -> WordID? { numbers[text].map(WordID.init) }

    /// The word a spelling belongs to: itself, or the word it is a form of. "Mice" gives "mouse".
    public func lookUp(_ spelling: String) -> WordID? { words(spelled: spelling).first }

    /// Every word a spelling can belong to, the likeliest first: "saw" is a tool and a form of "see". A form of a word of a common set
    /// comes before a word of a rarer set: "ran" is from "run", and only then yarn on a winch.
    public func words(spelled spelling: String) -> [WordID] {
        for text in [spelling, spelling.lowercased()] {
            let itself = number(of: text), bases = read("SELECT DISTINCT word FROM form WHERE text = ? ORDER BY word", .text(text)) { $0.int(0) }
            let found = (itself.map { [$0] } ?? []) + bases.filter { $0 != itself }
            if !found.isEmpty { return found.sorted { tiers[$0] < tiers[$1] } }
        }
        return []
    }

    // MARK: one word, from the file

    public func word(_ id: WordID) -> Word {
        let more = try? database.first("SELECT ipa, origin, sources FROM word WHERE id = ?", .int(id)) { ($0.optionalText(0), $0.optionalText(1), $0.int(2)) }
        return Word(id: id, text: text(id), tier: tier(id), head: head(id), frequency: frequency(id), difficulty: difficulty(id), field: field(id),
                    isOffensive: isOffensive(id), isOldFashioned: flags[id] & Flag.oldFashioned != 0, hasKnownField: hasKnownField(id),
                    sources: Sources(rawValue: more?.2 ?? 0), pronunciation: more?.0, origin: more?.1, testedSense: testedSense(id))
    }

    public func senses(of id: WordID) -> [Sense] {
        read("SELECT ord, pos, gloss, brief, labels, source, cluster FROM sense WHERE word = ? ORDER BY ord", .int(id)) { row in
            let definition = row.text(2), shown = row.int(3), bits = row.int(4)
            let brief = shown < definition.unicodeScalars.count ? definition.slice(0..<shown).replacing(/[ ,;:(–]+$/, with: "") + "…" : definition
            return Sense(id: row.int(0), part: PartOfSpeech(rawValue: row.int(1)) ?? .noun, definition: definition, brief: brief,
                         labels: labels.enumerated().filter { bits & (1 << $0.offset) != 0 }.map(\.element),
                         origin: Origin(rawValue: row.int(5)) ?? .wordNet, cluster: row.int(6))
        }
    }

    /// The meaning to show next to a word in a list.
    public func definition(of id: WordID) -> String {
        read("SELECT gloss FROM sense WHERE word = ? AND ord = ?", .int(id), .int(testedSense(id) ?? 0)) { $0.text(0) }.first ?? ""
    }

    public func examples(of id: WordID) -> [Example] {
        read(Self.exampleQuery + "WHERE word = ? ORDER BY example.id", .int(id), read: Self.example)
    }

    public func example(_ number: Int) -> Example? {
        read(Self.exampleQuery + "WHERE example.id = ?", .int(number), read: Self.example).first
    }

    /// Sentences of other words where this word would make no sense.
    public func misuses(of id: WordID) -> [Example] {
        numbers("misuse", of: id).compactMap(example)
    }

    /// Words of the same kind that are safe wrong options, the most tempting first.
    public func wrongOptions(for id: WordID) -> [WordID] { numbers("near", of: id) }

    /// Wrong options when the opposite of a word is asked: none of them is an opposite too.
    public func wrongOpposites(for id: WordID) -> [WordID] { numbers("against", of: id) }

    public func links(of id: WordID) -> [Link] {
        read("SELECT sense, kind, other FROM link WHERE word = ? ORDER BY sense, kind, other", .int(id)) {
            Link(sense: $0.int(0), kind: $0.int(1) == 0 ? .synonym : .antonym, other: $0.int(2))
        }
    }

    public func forms(of id: WordID) -> [WordForm] {
        read("SELECT text, kind FROM form WHERE word = ? ORDER BY kind, ord", .int(id)) { WordForm(text: $0.text(0), kind: FormKind(rawValue: $0.int(1)) ?? .variant) }
    }

    /// The usual spelling of a word in one form: ("go", .past) gives "went".
    public func spelling(of id: WordID, as kind: FormKind?) -> String {
        guard let kind else { return text(id) }
        return read("SELECT text FROM form WHERE word = ? AND kind = ? ORDER BY ord LIMIT 1", .int(id), .int(kind.rawValue)) { $0.text(0) }.first ?? text(id)
    }

    /// The members of a word's family, its head first.
    public func family(of id: WordID) -> [WordID] {
        read("SELECT id FROM word WHERE head = ? ORDER BY id <> head, id", .int(head(id))) { $0.int(0) }
    }

    /// The entry of Webster's Revised Unabridged Dictionary of 1913.
    public func oldEntry(of id: WordID) -> String? {
        read("SELECT text FROM old_entry WHERE word = ?", .int(id)) { $0.text(0) }.first
    }

    public func parts(of id: WordID) -> [WordPart] {
        read("SELECT id, part, kind, language, meaning FROM root JOIN word_root ON root = id WHERE word = ? ORDER BY id", .int(id), read: Self.part)
    }

    public func allParts() -> [WordPart] {
        read("SELECT id, part, kind, language, meaning FROM root ORDER BY id", read: Self.part)
    }

    /// The most useful words that have a part, heads of families only.
    public func words(with part: WordPart, limit: Int = 12) -> [WordID] {
        read("SELECT word FROM word_root JOIN word ON id = word WHERE root = ? AND head = id ORDER BY word LIMIT ?", .int(part.id), .int(limit)) { $0.int(0) }
    }

    public func passage(_ number: Int) -> Passage? {
        let gaps = read("SELECT start, length, word, form FROM gap WHERE passage = ? ORDER BY start", .int(number)) {
            Passage.Gap(range: $0.int(0)..<$0.int(0) + $0.int(1), word: $0.int(2), form: $0.optionalInt(3).flatMap(FormKind.init))
        }
        return read("SELECT passage.id, passage.text, credit.text, difficulty FROM passage JOIN credit ON credit.id = credit WHERE passage.id = ?", .int(number)) {
            Passage(id: $0.int(0), text: $0.text(1), credit: $0.text(2), difficulty: Double($0.int(3)) / 100, gaps: gaps)
        }.first
    }

    /// Passages whose gaps are near this difficulty, or that hold one of these words.
    public func passages(near difficulty: Double, limit: Int) -> [Int] {
        read("SELECT id FROM passage ORDER BY abs(difficulty - ?), id LIMIT ?", .int(Int(difficulty * 100)), .int(limit)) { $0.int(0) }
    }

    public func passages(with id: WordID) -> [Int] {
        read("SELECT DISTINCT passage FROM gap WHERE word = ? ORDER BY passage", .int(id)) { $0.int(0) }
    }

    public func madeUpWords() -> [String] {
        read("SELECT text FROM pseudoword ORDER BY text") { $0.text(0) }
    }

    /// What exams and school systems expect, and how many words native speakers know.
    public func exams() -> [Exam] {
        read("SELECT id, country, name, kind, value, low, high, note, source FROM exam ORDER BY id") { row in
            let measure: Exam.Measure = switch row.int(3) {
            case 0: .words(row.int(4))
            case 1: .level(CEFR(rawValue: row.int(4)) ?? .a1)
            default: .natives(low: row.int(5), middle: row.int(4), high: row.int(6))
            }
            return Exam(id: row.int(0), country: row.text(1), name: row.text(2), measure: measure, note: row.text(7), source: row.text(8))
        }
    }

    public func sources() -> [Source] {
        read("SELECT id, name, licence, home, credit, gives FROM source ORDER BY name") {
            Source(id: $0.text(0), name: $0.text(1), licence: $0.text(2), home: $0.text(3), credit: $0.text(4), gives: $0.text(5))
        }
    }

    // MARK: finding words

    /// Every word from A to Z.
    public func alphabetical() -> [WordID] {
        read("SELECT id FROM word ORDER BY text COLLATE NOCASE, id") { $0.int(0) }
    }

    /// Words that start like this, or that have a form that does. The word itself and the most useful words come first.
    public func search(_ query: String, limit: Int = 60) -> [WordID] {
        let start = query.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "’", with: "'").lowercased()
        guard !start.isEmpty else { return [] }
        let end = start + "\u{FFFF}"
        let exact = words(spelled: start)
        let words = read("SELECT id FROM word WHERE text >= ? COLLATE NOCASE AND text < ? COLLATE NOCASE ORDER BY id LIMIT ?", .text(start), .text(end), .int(limit)) { $0.int(0) }
        let forms = words.count >= limit ? [] : read("SELECT word FROM form WHERE text >= ? AND text < ? ORDER BY word LIMIT ?", .text(start), .text(end), .int(limit)) { $0.int(0) }
        var seen = Set<WordID>()
        return Array((exact + words + forms).filter { seen.insert($0).inserted }.prefix(limit))
    }

    // MARK: reading

    /// The file is checked when the app is built, so a query on it cannot fail; if it does, there is nothing to show.
    private func read<T>(_ sql: String, _ values: Value..., read: (Row) throws -> T) -> [T] {
        (try? database.rows(sql, values, read: read)) ?? []
    }

    private func numbers(_ column: String, of id: WordID) -> [WordID] {
        read("SELECT \(column) FROM word WHERE id = ?", .int(id)) { Self.numbers(in: $0.blob(0)) }.first ?? []
    }

    /// Lists of words are stored seven bits at a time, lowest first.
    static func numbers(in data: Data) -> [WordID] {
        var out: [WordID] = [], number = 0, shift = 0
        for byte in data {
            number |= Int(byte & 127) << shift
            if byte < 128 {
                out.append(number)
                (number, shift) = (0, 0)
            } else {
                shift += 7
            }
        }
        return out
    }

    private static let exampleQuery = "SELECT example.id, word, sense, example.text, start, length, form, source, credit.text, fit, near FROM example LEFT JOIN credit ON credit.id = credit "

    private static func example(_ row: Row) -> Example {
        Example(id: row.int(0), word: row.int(1), sense: row.optionalInt(2), text: row.text(3), range: row.int(4)..<row.int(4) + row.int(5),
                form: row.optionalInt(6).flatMap(FormKind.init), origin: Origin(rawValue: row.int(7)) ?? .book, credit: row.optionalText(8),
                fit: Double(row.int(9)) / 100, wrong: numbers(in: row.blob(10)))
    }

    private static func part(_ row: Row) -> WordPart {
        WordPart(id: row.int(0), part: row.text(1), kind: row.text(2), language: row.text(3), meaning: row.text(4))
    }
}
