//
//  LeeoGiftTermTests.swift
//  LeeoKitTests
//
//  구독 선물(1개월 · 1년)은 평생 선물과 다른 묶음을 쓰고, 월 구독 선물은 채택 보상 묶음과 같은 묶음을 쓴다.
//

import XCTest
@testable import LeeoKit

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
}
