import Foundation

/// A piece of text with one look.
public struct TextRun: Equatable, Sendable {
    public enum Style: Equatable, Sendable { case plain, italic, bold, smallCapitals, raised, lowered, crossReference }
    public let text: String
    public let style: Style

    public init(_ text: String, _ style: Style = .plain) { (self.text, self.style) = (text, style) }
}

/// One entry of Merriam-Webster's Collegiate Dictionary, as their API sent it. It is only ever held in memory.
public struct OfficialEntry: Equatable, Sendable, Identifiable {
    public struct Sense: Equatable, Sendable {
        /// "1", "1 a", "b (2)", or empty.
        public let number: String
        /// "transitive verb", above the first sense it applies to.
        public let group: String?
        public let labels: [String]
        public let text: [TextRun]
        public let examples: [[TextRun]]
    }

    public struct RunOn: Equatable, Sendable {
        public let word: String
        public let function: String
    }

    public let id: String
    public let headword: String
    public let homograph: Int?
    public let function: String
    public let pronunciations: [String]
    public let senses: [Sense]
    public let runOns: [RunOn]
    public let origin: [TextRun]
    public let firstUse: String?
    public let isOffensive: Bool
}

/// Reads the replies of the Collegiate Dictionary API: https://dictionaryapi.com/products/json.
/// Anything unexpected is left out, never guessed.
enum OfficialReply {
    enum Content: Equatable { case entries([OfficialEntry]), suggestions([String]), badKey, unreadable }

    static func read(_ data: Data) -> Content {
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            // a wrong key is answered in plain words
            return String(decoding: data.prefix(200), as: UTF8.self).localizedCaseInsensitiveContains("key") ? .badKey : .unreadable
        }
        guard let list = json as? [Any] else { return .unreadable }
        if let words = list as? [String] { return .suggestions(words) }
        return .entries(list.compactMap { ($0 as? [String: Any]).flatMap(entry) })
    }

    private static func entry(_ e: [String: Any]) -> OfficialEntry? {
        guard let meta = e["meta"] as? [String: Any], let id = meta["id"] as? String, let hwi = e["hwi"] as? [String: Any], let headword = hwi["hw"] as? String else { return nil }
        var senses: [OfficialEntry.Sense] = []
        for definition in e["def"] as? [[String: Any]] ?? [] {
            var group = definition["vd"] as? String
            for sequence in definition["sseq"] as? [Any] ?? [] { collect(sequence, group: &group, into: &senses) }
        }
        if senses.isEmpty {
            senses = (e["shortdef"] as? [String] ?? []).enumerated().map { .init(number: "\($0.offset + 1)", group: nil, labels: [], text: [TextRun(": " + $0.element)], examples: []) }
        }
        let runOns = (e["uros"] as? [[String: Any]] ?? []).compactMap { r in (r["ure"] as? String).map { OfficialEntry.RunOn(word: dotted($0), function: r["fl"] as? String ?? "") } }
        let origin = (e["et"] as? [[Any]] ?? []).filter { $0.first as? String == "text" }.compactMap { $0.last as? String }.flatMap(runs)
        let date = (e["date"] as? String).map { runs($0).map(\.text).joined().trimmingCharacters(in: .whitespaces) }
        return OfficialEntry(id: id, headword: dotted(headword), homograph: e["hom"] as? Int, function: e["fl"] as? String ?? "",
                             pronunciations: (hwi["prs"] as? [[String: Any]] ?? []).compactMap { $0["mw"] as? String }, senses: senses, runOns: runOns, origin: origin,
                             firstUse: date?.isEmpty == false ? date : nil, isOffensive: meta["offensive"] as? Bool ?? false)
    }

    /// Walks the nested lists of senses: ["sense", {...}], ["bs", {"sense": {...}}], ["pseq", [...]], or a list of those.
    private static func collect(_ item: Any, group: inout String?, into out: inout [OfficialEntry.Sense]) {
        guard let list = item as? [Any] else { return }
        guard let kind = list.first as? String, list.count == 2 else {
            for x in list { collect(x, group: &group, into: &out) }
            return
        }
        switch kind {
        case "sense", "sen":
            guard let sense = list[1] as? [String: Any], let found = read(sense, group: group) else { return }
            out.append(found)
            group = nil
        case "bs":
            if let sense = (list[1] as? [String: Any])?["sense"] { collect(["sense", sense], group: &group, into: &out) }
        case "pseq":
            for x in list[1] as? [Any] ?? [] { collect(x, group: &group, into: &out) }
        default:
            return
        }
    }

    private static func read(_ sense: [String: Any], group: String?) -> OfficialEntry.Sense? {
        var (text, examples) = content(sense["dt"])
        if let more = sense["sdsense"] as? [String: Any] {
            let (also, others) = content(more["dt"])
            text += [TextRun("; "), TextRun((more["sd"] as? String ?? "also") + " ", .italic)] + also
            examples += others
        }
        guard !text.isEmpty else { return nil }
        let labels = (sense["lbs"] as? [String] ?? []) + (sense["sls"] as? [String] ?? [])
        return .init(number: sense["sn"] as? String ?? "", group: group, labels: labels, text: trimmed(text), examples: examples)
    }

    /// The text and the example sentences of a "dt" list, with usage notes after a dash.
    private static func content(_ dt: Any?) -> (text: [TextRun], examples: [[TextRun]]) {
        var text: [TextRun] = [], examples: [[TextRun]] = []
        for item in dt as? [[Any]] ?? [] where item.count == 2 {
            switch item[0] as? String {
            case "text": text += runs(item[1] as? String ?? "")
            case "vis": examples += (item[1] as? [[String: Any]] ?? []).compactMap { $0["t"] as? String }.map(runs)
            case "uns":
                for note in item[1] as? [Any] ?? [] {
                    let (words, more) = content(note)
                    text += [TextRun(" — ")] + words
                    examples += more
                }
            default: continue
            }
        }
        return (text, examples)
    }

    /// "vo*lu*mi*nous" to "vo·lu·mi·nous".
    private static func dotted(_ word: String) -> String { word.replacingOccurrences(of: "*", with: "·") }

    private static func trimmed(_ runs: [TextRun]) -> [TextRun] {
        var runs = runs
        if let first = runs.first { runs[0] = TextRun(String(first.text.drop { $0 == " " }), first.style) }
        if let last = runs.last { runs[runs.count - 1] = TextRun(last.text.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression), last.style) }
        return runs.filter { !$0.text.isEmpty }
    }

    private static let styles: [String: TextRun.Style] = ["it": .italic, "qword": .italic, "wi": .italic, "parahw": .bold, "phrase": .bold, "b": .bold, "sc": .smallCapitals, "sup": .raised, "inf": .lowered]

    /// Turns their markup into runs: "{bc}having great {a_link|volume}" gives ": having great volume".
    static func runs(_ markup: String) -> [TextRun] {
        var out: [TextRun] = [], open: [TextRun.Style] = [], rest = Substring(markup)
        func add(_ text: some StringProtocol, _ style: TextRun.Style? = nil) {
            guard !text.isEmpty else { return }
            let style = style ?? open.last ?? .plain
            if let last = out.last, last.style == style { out[out.count - 1] = TextRun(last.text + text, style) } else { out.append(TextRun(String(text), style)) }
        }
        while let start = rest.firstIndex(of: "{") {
            add(rest[..<start])
            guard let end = rest[start...].firstIndex(of: "}") else {
                rest = rest[start...].dropFirst()
                continue
            }
            let parts = rest[rest.index(after: start)..<end].split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            rest = rest[rest.index(after: end)...]
            let name = parts[0]
            if let style = styles[name] {
                open.append(style)
            } else if name.hasPrefix("/"), styles[String(name.dropFirst())] != nil {
                _ = open.popLast()
            } else {
                switch name {
                case "bc": add(": ", .bold)
                case "ldquo": add("“")
                case "rdquo": add("”")
                case "p_br": add("\n")
                case "sx", "dxt", "a_link", "d_link", "i_link", "et_link", "mat": add((parts.count > 1 ? parts[1] : "").replacingOccurrences(of: ":\\d+$", with: "", options: .regularExpression), .crossReference)
                default: break // groups such as {dx} hold text that is read on its own; {ds} is not shown
                }
            }
        }
        add(rest)
        return out
    }
}
