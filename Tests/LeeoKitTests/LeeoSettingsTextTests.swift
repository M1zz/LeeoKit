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

#if !os(watchOS)
import SwiftUI

/// 앱이 쓰는 그대로 불러 본다 — README 의 호출 꼴이 빌드되는지를 지킨다(4.0.0 은 이 꼴로 부를 수 없었다).
@MainActor
final class LeeoSettingsCallShapeTests: XCTestCase {
    private enum Spec: LeeoAppSpec {
        static let appName = "Test"
        static let developerEmail = "test@example.com"
        static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.example.test")
        static let legal = LeeoLegalConfig(privacyURL: URL(string: "https://example.com/privacy")!,
                                           supportURL: URL(string: "https://example.com/support")!)
        static let monetization = LeeoMonetization.free
    }

    func testSettingsListIsCalledWithTheSpecType() {
        let list = LeeoSettingsList(Spec.self) {
            LeeoPlanSection<Spec>(tiers: ["Plus", "Pro"], plan: nil) { EmptyView() }
        } content: {
            Section("알림") { Text("고유 설정") }
        }
        _ = list.body
    }

    func testRowLabelTakesAppKeysAndTranslatedText() {
        // 그냥 적은 글은 앱의 번역 파일에서 찾아야 한다 — 이미 번역된 글로 받으면 모든 언어에 원문이 나온다(v4.2.0).
        XCTAssertEqual(LeeoRowLabel("가져오기", systemImage: "square.and.arrow.down").title,
                       Text(LocalizedStringKey("가져오기")))
        let translated: String = LeeoRoadmapText.entry
        XCTAssertEqual(LeeoRowLabel(translated, systemImage: "map").title, Text(verbatim: translated))
    }

    func testRoadmapOpensFeedbackByItself() {
        XCTAssertNotNil(LeeoRoadmapView<Spec>().suggest)
    }
}
#endif
