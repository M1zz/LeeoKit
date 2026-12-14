import XCTest
@testable import LeeoKit

/// 보상은 평생이 아니라 1년 — 허브가 보낸 `·1y` 등급을 알아보고, 표시는 그 나라 말로.
final class LeeoFeedbackRewardYearTests: XCTestCase {
    func testDefaultTiersAreOneYear() {
        XCTAssertTrue(LeeoFeedbackRewards.isOneYear(LeeoFeedbackRewards.firstTier))
        XCTAssertTrue(LeeoFeedbackRewards.isOneYear(LeeoFeedbackRewards.secondTier))
    }

    func testDisplayNameDropsMarker() {
        let shown = LeeoFeedbackRewards.displayName("Pro·1y")
        XCTAssertFalse(shown.contains("·1y"))
        XCTAssertTrue(shown.contains("Pro"))
    }

    func testPlainTierUnchanged() {
        XCTAssertEqual(LeeoFeedbackRewards.displayName("Pro"), "Pro")
        XCTAssertFalse(LeeoFeedbackRewards.isOneYear("Pro"))
    }
}
