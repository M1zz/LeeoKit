import XCTest
@testable import LeeoKit

/// 보상은 평생이 아니라 1개월 — 허브가 보낸 `·1m` 등급을 알아보고, 표시는 그 나라 말로.
final class LeeoFeedbackRewardMonthTests: XCTestCase {
    func testDefaultTiersAreOneYear() {
        XCTAssertTrue(LeeoFeedbackRewards.isReward(LeeoFeedbackRewards.firstTier))
        XCTAssertTrue(LeeoFeedbackRewards.isReward(LeeoFeedbackRewards.secondTier))
    }

    func testDisplayNameDropsMarker() {
        let shown = LeeoFeedbackRewards.displayName("Pro·1m")
        XCTAssertFalse(shown.contains("·1m"))
        XCTAssertTrue(shown.contains("Pro"))
    }

    func testPlainTierUnchanged() {
        XCTAssertEqual(LeeoFeedbackRewards.displayName("Pro"), "Pro")
        XCTAssertFalse(LeeoFeedbackRewards.isReward("Pro"))
    }
}
