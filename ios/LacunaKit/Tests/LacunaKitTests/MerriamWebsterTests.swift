import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import LacunaKit

/// Their API is never called here. The replies are made up, in the format they document.
final class MerriamWebsterTests: XCTestCase {
    static let key = "00000000-1111-2222-3333-444444444444"
    static let entry = Data(#"[{"meta": {"id": "zorp:1", "offensive": false}, "hom": 1, "hwi": {"hw": "zorp", "prs": [{"mw": "ˈzȯrp"}]}, "fl": "noun", "def": [{"sseq": [[["sense", {"sn": "1", "dt": [["text", "{bc}a made-up thing"]]}]]]}]}]"#.utf8)

    /// Answers requests from a list, and remembers them.
    actor Server {
        var requests: [URLRequest] = [], replies: [(Data, Int)]
        init(_ replies: [(Data, Int)]) { self.replies = replies }
        func answer(_ request: URLRequest) throws -> (Data, Int) {
            requests.append(request)
            guard !replies.isEmpty else { throw URLError(.notConnectedToInternet) }
            return replies.removeFirst()
        }
    }

    private func lookUp(_ replies: [(Data, Int)], word: String = "zorp", key: String = MerriamWebsterTests.key, logo: Data? = nil) async -> (MerriamWebster.Reply, [URLRequest]) {
        let server = Server(replies), reply = await MerriamWebster(fetch: { try await server.answer($0) }).lookUp(word, key: key, logo: logo)
        return (reply, await server.requests)
    }

    func testOneTapOneRequest() async throws {
        let image = Data([1, 2, 3])
        let (reply, requests) = await lookUp([(Self.entry, 200), (image, 200)], word: "zorp's/zip")
        guard case .entries(let entries, let logo) = reply else { return XCTFail("\(reply)") }
        XCTAssertEqual(entries.map(\.headword), ["zorp"])
        XCTAssertEqual(logo, image)
        XCTAssertNil(reply.message)
        XCTAssertEqual(requests.count, 2, "the entry and their logo")
        let url = try XCTUnwrap(requests[0].url)
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "www.dictionaryapi.com")
        XCTAssertTrue(url.absoluteString.hasPrefix("https://www.dictionaryapi.com/api/v3/references/collegiate/json/zorp"), url.absoluteString)
        XCTAssertEqual(url.query, "key=\(Self.key)")
        XCTAssertEqual(requests[0].cachePolicy, .reloadIgnoringLocalCacheData, "nothing is kept on the disk")
        let (_, next) = await lookUp([(Self.entry, 200)], logo: image)
        XCTAssertEqual(next.count, 1, "the logo is asked for once")
    }

    func testEveryAnswerHasAMessage() async {
        let cases: [([(Data, Int)], MerriamWebster.Reply)] = [
            ([(Data(#"["zoom", "zip"]"#.utf8), 200)], .suggestions(["zoom", "zip"])), ([(Data("[]".utf8), 200)], .suggestions([])), ([(Data("Invalid API key. Not subscribed for this reference.".utf8), 200)], .badKey),
            ([(Data(), 403)], .badKey), ([(Data(), 500)], .failed), ([(Data("<html>".utf8), 200)], .failed), ([], .offline),
            ([(Self.entry, 200), (Data(), 200)], .failed), ([(Self.entry, 200), (Data([1]), 404)], .failed), ([(Self.entry, 200)], .offline),
        ]
        for (replies, expected) in cases {
            let (reply, _) = await lookUp(replies)
            XCTAssertEqual(reply, expected)
            XCTAssertFalse(reply.message?.isEmpty ?? true)
        }
        XCTAssertNotEqual(MerriamWebster.Reply.suggestions([]).message, MerriamWebster.Reply.suggestions(["zip"]).message)
        XCTAssertFalse(MerriamWebster.Reply.limitReached.message!.isEmpty)
        let (reply, requests) = await lookUp([(Self.entry, 200)], key: "not a key")
        XCTAssertEqual(reply, .badKey)
        XCTAssertEqual(requests.count, 0, "a text that cannot be a key is never sent")
    }

    func testTheShapeOfAKey() {
        XCTAssertTrue(MerriamWebster.isPlausible(key: Self.key))
        for bad in ["", "abc", Self.key + "0", " " + Self.key, Self.key + "\n", "0000000g-1111-2222-3333-444444444444"] { XCTAssertFalse(MerriamWebster.isPlausible(key: bad), bad) }
    }

    func testAThousandLookupsADay() {
        var quota = MerriamWebster.Quota()
        for _ in 0..<MerriamWebster.dailyLimit { XCTAssertTrue(quota.take(day(0), calendar: utc)) }
        XCTAssertFalse(quota.take(day(0, hour: 23), calendar: utc))
        XCTAssertEqual(quota.used, 1000)
        XCTAssertTrue(quota.take(day(1, hour: 0.1), calendar: utc), "the count starts again at midnight")
        XCTAssertEqual(quota.used, 1)
    }

    /// The real network path, against a server on this machine.
    func testTheRealConnection() async throws {
        let server = try LocalServer(body: Self.entry)
        let there = MerriamWebster(api: server.url.appendingPathComponent("json/"), logo: server.url.appendingPathComponent("logo.png"))
        guard case .entries(let entries, let logo) = await there.lookUp("zorp", key: Self.key, logo: nil) else { return XCTFail("no reply") }
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(logo, Self.entry)
        server.stop()
        let gone = await MerriamWebster(api: server.url, logo: server.url).lookUp("zorp", key: Self.key, logo: nil)
        XCTAssertEqual(gone, .offline)
        XCTAssertEqual(MerriamWebster.site.host, "dictionaryapi.com")
    }
}

/// A web server that gives everybody the same answer.
private final class LocalServer: @unchecked Sendable {
    let url: URL
    private let socket: Int32

    init(body: Data) throws {
        #if canImport(Glibc)
        let kind = Int32(SOCK_STREAM.rawValue)
        #else
        let kind = SOCK_STREAM
        #endif
        let descriptor = Foundation.socket(AF_INET, kind, 0)
        socket = descriptor
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isOpen = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, size) == 0 && listen(descriptor, 8) == 0 && getsockname(descriptor, $0, &size) == 0 }
        }
        guard isOpen else { throw URLError(.cannotConnectToHost) }
        url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))/")!
        let reply = Data("HTTP/1.1 200 OK\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8) + body
        Thread.detachNewThread {
            while true {
                let client = accept(descriptor, nil, nil)
                guard client >= 0 else { return }
                var buffer = [UInt8](repeating: 0, count: 4096)
                _ = recv(client, &buffer, buffer.count, 0)
                _ = reply.withUnsafeBytes { send(client, $0.baseAddress, reply.count, 0) }
                close(client)
            }
        }
    }

    func stop() {
        shutdown(socket, Int32(SHUT_RDWR))
        close(socket)
    }
}

/// Reading their format. Anything unexpected is left out, never guessed.
final class OfficialReplyTests: XCTestCase {
    private func read(_ json: String) -> OfficialReply.Content { OfficialReply.read(Data(json.utf8)) }

    func testAWholeEntry() throws {
        let json = #"""
        [{"meta": {"id": "zorp:2", "offensive": true}, "hom": 2, "hwi": {"hw": "zorp*ing", "prs": [{"mw": "ˈzȯr-piŋ"}, {"l": "or"}]}, "fl": "verb",
          "def": [{"vd": "transitive verb", "sseq": [
             [["sense", {"sn": "1 a", "lbs": ["chiefly British"], "sls": ["informal"], "dt": [["text", "{bc}to make {it}very{/it} blue "], ["vis", [{"t": "she {wi}zorped{/wi} the wall"}]], ["wsgram", "x"]]}],
              ["sense", {"sn": "b", "dt": [["text", "{bc}{sx|paint||}"], ["uns", [[["text", "used of walls"], ["vis", [{"t": "a zorped wall"}]]]]]], "sdsense": {"sd": "especially", "dt": [["text", "{bc}to paint badly"]]}}]],
             [["pseq", [["bs", {"sense": {"sn": "2", "dt": [["text", "{bc}to go {a_link|away}"]]}}], ["sense", {"sn": "(1)", "dt": [["text", "{bc}to leave"]]}]]]],
             [["sen", {"sn": "3"}], ["sense", 5], ["odd", {}]]
          ]}, {"vd": "intransitive verb", "sseq": [[["sense", {"dt": [["text", "{bc}to be blue"]]}]]]}],
          "uros": [{"ure": "zorp*er", "fl": "noun"}, {"fl": "adverb"}], "et": [["text", "Middle Zorpish {it}zorpen{/it}"], ["et_snote", []]], "date": "1914{ds|t|1||}"},
         {"hwi": {"hw": "nothing"}}, 7]
        """#
        guard case .entries(let entries) = read(json) else { return XCTFail() }
        XCTAssertEqual(entries.count, 1)
        let entry = try XCTUnwrap(entries.first)
        XCTAssertEqual([entry.id, entry.headword, entry.function, entry.firstUse], ["zorp:2", "zorp·ing", "verb", "1914"])
        XCTAssertEqual(entry.homograph, 2)
        XCTAssertTrue(entry.isOffensive)
        XCTAssertEqual(entry.pronunciations, ["ˈzȯr-piŋ"])
        XCTAssertEqual(entry.senses.map(\.number), ["1 a", "b", "2", "(1)", ""])
        XCTAssertEqual(entry.senses.map(\.group), ["transitive verb", nil, nil, nil, "intransitive verb"])
        XCTAssertEqual(entry.senses[0].labels, ["chiefly British", "informal"])
        XCTAssertEqual(entry.senses[0].text, [TextRun(": ", .bold), TextRun("to make "), TextRun("very", .italic), TextRun(" blue")])
        XCTAssertEqual(entry.senses[0].examples, [[TextRun("she "), TextRun("zorped", .italic), TextRun(" the wall")]])
        XCTAssertEqual(entry.senses[1].text.map(\.text).joined(), ": paint — used of walls; especially : to paint badly")
        XCTAssertEqual(entry.senses[1].text[1], TextRun("paint", .crossReference))
        XCTAssertEqual(entry.senses[1].examples.count, 1)
        XCTAssertEqual(entry.runOns, [OfficialEntry.RunOn(word: "zorp·er", function: "noun")])
        XCTAssertEqual(entry.origin.map(\.text), ["Middle Zorpish ", "zorpen"])
    }

    func testAShortEntry() {
        guard case .entries(let entries) = read(#"[{"meta": {"id": "zip"}, "hwi": {"hw": "zip"}, "shortdef": ["to go fast", "nothing"], "date": " "}]"#) else { return XCTFail() }
        XCTAssertEqual(entries[0].senses.map(\.number), ["1", "2"])
        XCTAssertEqual(entries[0].senses[0].text, [TextRun(": to go fast")])
        XCTAssertNil(entries[0].firstUse)
        XCTAssertEqual(entries[0].function, "")
        XCTAssertFalse(entries[0].isOffensive)
    }

    func testOtherReplies() {
        XCTAssertEqual(read(#"["zip", "zap"]"#), .suggestions(["zip", "zap"]))
        XCTAssertEqual(read("Invalid API key."), .badKey)
        XCTAssertEqual(read("Service unavailable"), .unreadable)
        XCTAssertEqual(read(#"{"a": 1}"#), .unreadable)
        XCTAssertEqual(read(#"[{"meta": {}}]"#), .entries([]))
    }

    func testTheirMarkup() {
        func runs(_ text: String) -> [TextRun] { OfficialReply.runs(text) }
        XCTAssertEqual(runs("{bc}having {a_link|volume}"), [TextRun(": ", .bold), TextRun("having "), TextRun("volume", .crossReference)])
        XCTAssertEqual(runs("{ldquo}x{rdquo}{p_br}y"), [TextRun("“x”\ny")])
        XCTAssertEqual(runs("H{inf}2{/inf}O 10{sup}3{/sup} {sc}AD{/sc} {b}b{/b}"),
                       [TextRun("H"), TextRun("2", .lowered), TextRun("O 10"), TextRun("3", .raised), TextRun(" "), TextRun("AD", .smallCapitals), TextRun(" "), TextRun("b", .bold)])
        XCTAssertEqual(runs("{dx}see {dxt|zip:2||}{/dx}{unknown|x}"), [TextRun("see "), TextRun("zip", .crossReference)])
        XCTAssertEqual(runs("{it}a {bc}b{/it}{/it}c"), [TextRun("a ", .italic), TextRun(": ", .bold), TextRun("b", .italic), TextRun("c")])
        XCTAssertEqual(runs("an open { brace"), [TextRun("an open  brace")])
        XCTAssertEqual(runs("{mat}{sx}"), [])
        XCTAssertEqual(runs(""), [])
    }
}
