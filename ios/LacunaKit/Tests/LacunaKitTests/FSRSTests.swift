import XCTest
@testable import LacunaKit

final class FSRSTests: XCTestCase {
    private struct History: Decodable {
        let retention: Double
        let reviews: [[Double]]
    }

    /// The scheduler equals py-fsrs 6.3.4 on 500 histories (scripts/fsrs-histories.py).
    func testEqualsTheReference() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures/fsrs-histories", withExtension: "json"))
        let histories = try JSONDecoder().decode([History].self, from: Data(contentsOf: url))
        XCTAssertEqual(histories.count, 500)
        for history in histories {
            let scheduler = FSRS(retention: history.retention)
            var memory: Memory?
            for r in history.reviews {
                let next = scheduler.review(memory, Grade(rawValue: Int(r[1]))!, after: Int(r[0]))
                XCTAssertEqual(next.stability, r[2], accuracy: 1e-9 * max(1, r[2]))
                XCTAssertEqual(next.difficulty, r[3], accuracy: 1e-9)
                XCTAssertEqual(scheduler.interval(next), Int(r[4]))
                memory = next
            }
        }
    }

    func testRecallFallsWithTime() {
        let memory = Memory(stability: 10, difficulty: 5)
        XCTAssertEqual(FSRS.recall(memory, after: 0), 1)
        XCTAssertEqual(FSRS.recall(memory, after: 10), 0.9, accuracy: 1e-12)
        XCTAssertLessThan(FSRS.recall(memory, after: 100), 0.75)
        XCTAssertEqual(FSRS.recall(memory, after: -3), 1, "a clock that went back does no harm")
        XCTAssertLessThan(FSRS(retention: 0.95).interval(memory), FSRS(retention: 0.8).interval(memory))
    }
}
