import XCTest
@testable import LeeoKit

final class LeeoFeedbackAdoptionTests: XCTestCase {

    private func item(_ id: String) -> LeeoSentFeedback {
        LeeoSentFeedback(id: id, type: "suggestion", excerpt: id, sentAt: Date())
    }

    func testAdoptionIsMergedAndMarksUnread() {
        let list = [item("a"), item("b")]
        let merged = LeeoFeedbackLedger.merging(
            replies: ["a": ("고마워요", Date())],
            adoptions: ["a": LeeoFeedbackAdoption(count: 3, goal: 10, nextTier: "Plus")],
            into: list)
        XCTAssertEqual(merged[0].adoption?.count, 3)
        XCTAssertEqual(merged[0].adoption?.remaining, 7)
        XCTAssertFalse(merged[0].replySeen)
        XCTAssertNil(merged[1].adoption)
    }

    func testProgressIsTheHighestCount() {
        var a = item("a"); a.adoption = LeeoFeedbackAdoption(count: 2, goal: 10, nextTier: "Plus")
        var b = item("b"); b.adoption = LeeoFeedbackAdoption(count: 4, goal: 10, nextTier: "Plus")
        XCTAssertEqual(LeeoFeedbackLedger.progress(in: [a, item("c"), b])?.count, 4)
        XCTAssertNil(LeeoFeedbackLedger.progress(in: [item("c")]))
    }

    func testFractionAndRemainingStayInRange() {
        let over = LeeoFeedbackAdoption(count: 12, goal: 10, nextTier: "Pro")
        XCTAssertEqual(over.fraction, 1)
        XCTAssertEqual(over.remaining, 0)
        XCTAssertEqual(LeeoFeedbackAdoption(count: 3, goal: 10, nextTier: "Plus").fraction, 0.3, accuracy: 0.0001)
    }

    func testOldLedgerWithoutAdoptionStillDecodes() throws {
        let old = #"[{"id":"x","type":"bug","excerpt":"e","sentAt":0,"replySeen":true}]"#
        let list = try JSONDecoder().decode([LeeoSentFeedback].self, from: Data(old.utf8))
        XCTAssertNil(list.first?.adoption)
    }
}
