import XCTest
@testable import LeeoKit

final class LeeoSupportAskTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    // MARK: 무엇을

    func testOffersPurchaseToPeopleWithoutThePaidTier() {
        XCTAssertEqual(LeeoSupportAskPolicy.kind(tipsOnSale: true, canSellPaidTier: true, ownsEverything: false), .purchase)
        XCTAssertEqual(LeeoSupportAskPolicy.kind(tipsOnSale: false, canSellPaidTier: true, ownsEverything: false), .purchase)
    }

    func testOffersTipsToPeopleWhoOwnEverythingOrWhenNothingIsSold() {
        XCTAssertEqual(LeeoSupportAskPolicy.kind(tipsOnSale: true, canSellPaidTier: true, ownsEverything: true), .tip)
        XCTAssertEqual(LeeoSupportAskPolicy.kind(tipsOnSale: true, canSellPaidTier: false, ownsEverything: false), .tip,
                       "요금제 화면을 열 수 없으면 팁만")
    }

    func testAsksNothingWhenThereIsNothingToOffer() {
        XCTAssertNil(LeeoSupportAskPolicy.kind(tipsOnSale: false, canSellPaidTier: true, ownsEverything: true),
                     "다 가졌고 팁도 없으면 묻지 않는다")
        XCTAssertNil(LeeoSupportAskPolicy.kind(tipsOnSale: false, canSellPaidTier: false, ownsEverything: false))
    }

    // MARK: 언제

    private func due(launches: Int = 9, days: Int = 30, events: Int = 20, quiet: Bool = true,
                     review: Date? = nil, asked: Date? = nil, tipped: Date? = nil,
                     laters: Int = 0, optedOut: Bool = false) -> Bool {
        LeeoSupportAskPolicy.isDue(launches: launches, daysSinceInstall: days, significantEvents: events,
                                   quietLaunch: quiet, lastReviewAt: review, lastAskedAt: asked, lastTipAt: tipped,
                                   laters: laters, optedOut: optedOut, now: now)
    }

    func testWaitsUntilTheAppHasClearlyHelped() {
        XCTAssertTrue(due())
        XCTAssertFalse(due(launches: 4), "실행 5번 전")
        XCTAssertFalse(due(days: 6), "설치 7일 전 — 처음 며칠은 묻지 않는다")
        XCTAssertFalse(due(events: 9), "해낸 일 10번 전")
        XCTAssertTrue(due(launches: 5, days: 7, events: 10))
    }

    func testNeverSharesALaunchWithAnythingElse() {
        XCTAssertFalse(due(quiet: false), "이번 실행에 공지 · 축하 · 리뷰 · 질문 · 페이월이 떴다")
        XCTAssertFalse(due(review: now.addingTimeInterval(-3600)), "한 시간 전에 리뷰를 물었다")
        XCTAssertTrue(due(review: now.addingTimeInterval(-2 * day)))
    }

    func testRespectsTheTipAskPolicy() {
        XCTAssertFalse(due(asked: now.addingTimeInterval(-59 * day)), "물은 뒤 60일")
        XCTAssertTrue(due(asked: now.addingTimeInterval(-61 * day)))
        XCTAssertFalse(due(tipped: now.addingTimeInterval(-179 * day)), "팁을 낸 뒤 180일")
        XCTAssertFalse(due(laters: 3), "'다음에' 세 번")
        XCTAssertFalse(due(optedOut: true), "'다시 보지 않기'")
    }

    // MARK: 같은 기록

    @MainActor
    func testSharesRecordsWithTheAppsOwnTipAsk() {
        let suite = "leeo.test.supportAsk.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let jar = LeeoTipJar(config: LeeoTipJarConfig(productIDs: ["com.example.tip.small"]), defaults: defaults)
        let record = jar.askRecord

        // 앱이 직접 띄운 부탁(.leeoTipAsk)이 남긴 기록을 저절로 묻는 부탁도 본다.
        jar.markAsked(covering: [LeeoTipMoment(id: "saved.5h", message: "")], now: now)
        XCTAssertEqual(record.lastAskedAt, now)
        XCTAssertFalse(record.mayAsk(now: now.addingTimeInterval(day)))

        // 저절로 묻는 부탁의 '다시 보지 않기' 는 앱의 부탁도 멈춘다.
        record.optOut()
        XCTAssertTrue(jar.optedOutOfAsks)
        XCTAssertNil(jar.momentToAsk(from: [LeeoTipMoment(id: "x", message: "")], now: now.addingTimeInterval(400 * day)))
    }

    @MainActor
    func testStageRemembersAnythingShownThisLaunch() {
        let stage = LeeoPromptStage.shared
        stage.reset()
        defer { stage.reset() }
        XCTAssertFalse(stage.anythingThisLaunch)
        XCTAssertTrue(stage.begin("notice", .notice))
        stage.end("notice")
        XCTAssertTrue(stage.anythingThisLaunch, "공지가 떴던 실행에는 응원을 묻지 않는다")

        stage.reset()
        stage.note("paywall")
        XCTAssertTrue(stage.anythingThisLaunch)
    }
}
