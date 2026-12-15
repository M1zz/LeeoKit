//
//  LeeoGiftTermTests.swift
//  LeeoKitTests
//
//  구독 선물(1개월 · 1년)은 평생 선물과 다른 묶음을 쓰고, 월 구독 선물은 채택 보상 묶음과 같은 묶음을 쓴다.
//

import XCTest
@testable import LeeoKit

private enum SubGiftSpec: LeeoAppSpec {
    static let appName = "SubGift"
    static let developerEmail = "leeo@kakao.com"
    static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.example.SubGift")
    static let legal = LeeoLegalConfig(privacyURL: URL(string: "https://example.com/privacy")!,
                                       supportURL: URL(string: "https://example.com/support")!)
    nonisolated(unsafe) static var gifts: [LeeoGiftConfig] = []
    static var monetization: LeeoMonetization {
        .freemium(LeeoPurchaseConfig(productIDs: ["app.plus.monthly", "app.plus.yearly",
                                                  "app.pro.monthly", "app.pro.yearly", "app.pro.lifetime"],
                                     gate: LeeoGatePolicy(proOnly: ["export"]),
                                     gift: gifts.first, moreGifts: Array(gifts.dropFirst())))
    }
}

final class LeeoGiftTermTests: XCTestCase {
    private func config(_ grants: String, term: LeeoGiftTerm, poolKey: String? = nil) -> LeeoGiftConfig {
        LeeoGiftConfig(productID: "gift.\(grants)", grantsProductID: grants,
                       containerIdentifier: "iCloud.test", poolKey: poolKey, term: term)
    }

    func test_평생_선물은_번들_ID_묶음() {
        XCTAssertEqual(config("app.pro", term: .lifetime).resolvedPoolKey(bundleID: "app"), "app")
    }

    func test_구독_선물은_구독_상품_묶음() {
        XCTAssertEqual(config("app.pro.monthly", term: .month).resolvedPoolKey(bundleID: "app"), "app#app.pro.monthly")
        XCTAssertEqual(config("app.pro.yearly", term: .year).resolvedPoolKey(bundleID: "app"), "app#app.pro.yearly")
    }

    func test_정한_poolKey_가_먼저() {
        XCTAssertEqual(config("app.pro.yearly", term: .year, poolKey: "custom").resolvedPoolKey(bundleID: "app"), "custom")
    }

    func test_기본은_평생() {
        let c = LeeoGiftConfig(productID: "g", grantsProductID: "p", containerIdentifier: "iCloud.t")
        XCTAssertEqual(c.term, .lifetime)
        XCTAssertFalse(c.term.isSubscription)
        XCTAssertTrue(LeeoGiftTerm.month.isSubscription)
    }

    func test_구독_선물만_이용권_이름이_있다() {
        XCTAssertNil(LeeoGiftText.passName(tier: "Pro", term: .lifetime))
        XCTAssertNotNil(LeeoGiftText.passName(tier: "Pro", term: .year))
        XCTAssertNotEqual(LeeoGiftText.optionTitle(tier: "Pro", term: .month),
                          LeeoGiftText.optionTitle(tier: "Pro", term: .year))
    }

    func test_상품_ID_로_기간을_읽는다() {
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "app.pro.monthly"), .month)
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "app.pro.1monthly"), .month)
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "month"), .month)
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "app.plus.annual"), .year)
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "app.pro.yearly"), .year)
        XCTAssertEqual(LeeoPreflight.giftTerm(ofProductID: "app.pro.lifetime"), .lifetime)
        XCTAssertNil(LeeoPreflight.giftTerm(ofProductID: "app.pro"), "기간 낱말이 없으면 모른다")
    }

    @MainActor
    func test_선물_기간과_받는_상품_기간이_어긋나면_잡는다() {
        func codes(_ gifts: [LeeoGiftConfig]) -> Set<String> {
            SubGiftSpec.gifts = gifts
            return Set(LeeoPreflight.audit(SubGiftSpec.self).map(\.code))
        }
        // 평생 + 등급마다 1개월 · 1년(Plus · Pro 네 개) — 묶음 열쇠가 상품마다 달라 겹치지 않는다.
        let ok = codes([
            config("app.pro.lifetime", term: .lifetime),
            config("app.plus.monthly", term: .month),
            config("app.plus.yearly", term: .year),
            config("app.pro.monthly", term: .month),
            config("app.pro.yearly", term: .year),
        ])
        XCTAssertTrue(ok.isDisjoint(with: ["gift.termMismatch", "gift.sharedPool", "gift.duplicateProduct", "gift.grantsNothing"]), "\(ok)")
        XCTAssertTrue(codes([config("app.pro.lifetime", term: .lifetime), config("app.pro.monthly", term: .year)])
            .contains("gift.termMismatch"), "1년 선물이 월 구독을 열면 1개월만 열린다")
        XCTAssertTrue(codes([config("app.pro.lifetime", term: .month)]).contains("gift.termMismatch"),
                      "구독 선물이 평생 상품을 열 수 없다")
        XCTAssertTrue(codes([config("app.pro.yearly", term: .lifetime)]).contains("gift.termMismatch"))
        SubGiftSpec.gifts = []
    }

    /// 구독 선물 값은 정가의 약 80% — 고르기 줄이 "-20%" 를 보인다. 5% 미만 · 정가 이상이면 보이지 않는다.
    func testDiscountPercent() {
        XCTAssertEqual(LeeoGiftStore.discountPercent(gift: 3900, regular: 4900), 20)   // 20.4 → 20
        XCTAssertEqual(LeeoGiftStore.discountPercent(gift: 7.99, regular: 9.99), 20)
        XCTAssertEqual(LeeoGiftStore.discountPercent(gift: 29000, regular: 39000), 26) // 25.6 → 26
        XCTAssertNil(LeeoGiftStore.discountPercent(gift: 4800, regular: 4900), "5% 미만은 내세우지 않는다")
        XCTAssertNil(LeeoGiftStore.discountPercent(gift: 4900, regular: 4900))
        XCTAssertNil(LeeoGiftStore.discountPercent(gift: 5900, regular: 4900))
        XCTAssertNil(LeeoGiftStore.discountPercent(gift: 1000, regular: 0))
    }
}
