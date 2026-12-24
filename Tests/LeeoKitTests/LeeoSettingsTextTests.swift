import XCTest
@testable import LeeoKit

final class LeeoSettingsTextTests: XCTestCase {
    func testFreeUserSeesEveryTier() {
        let title = LeeoSettingsText.upgradeTitle(tiers: ["Plus", "Pro"], current: nil)
        XCTAssertNotNil(title)
        XCTAssertTrue(title!.contains("Plus · Pro"))
    }

    func testMiddleTierIsOfferedTheTop() {
        let title = LeeoSettingsText.upgradeTitle(tiers: ["Plus", "Pro"], current: "plus")
        XCTAssertNotNil(title)
        XCTAssertTrue(title!.contains("Pro"))
        XCTAssertFalse(title!.contains("Plus"))
    }

    func testTopTierHasNoUpgradeRow() {
        XCTAssertNil(LeeoSettingsText.upgradeTitle(tiers: ["Plus", "Pro"], current: "Pro"))
        XCTAssertNil(LeeoSettingsText.upgradeTitle(tiers: ["Pro"], current: "Pro"))
    }

    /// 목록에 없는 등급(먼저 쓰던 분께 그대로 드린 칸 등)에게는 올리기를 권하지 않는다.
    func testUnknownTierHasNoUpgradeRow() {
        XCTAssertNil(LeeoSettingsText.upgradeTitle(tiers: ["Plus", "Pro"], current: "Max"))
        XCTAssertNil(LeeoSettingsText.upgradeTitle(tiers: [], current: nil))
    }
}
