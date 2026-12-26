#if canImport(StoreKit)
import XCTest
import StoreKit
@testable import LeeoKit

/// 애플의 보유 목록이 비었을 때 결제 기록만으로 무엇을 열지. 실제 구매 · 환불 · 만료는 앱(질문노트)의 시험이 굴려 본다.
final class LeeoOwnedPurchasesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func live(_ type: Product.ProductType, revoked: Bool = false, upgraded: Bool = false,
                      expiresIn: TimeInterval? = nil, state: Product.SubscriptionInfo.RenewalState? = nil) -> Bool {
        LeeoOwnedPurchases.isLive(type: type, revoked: revoked, upgraded: upgraded,
                                  expires: expiresIn.map { now.addingTimeInterval($0) }, state: state, now: now)
    }

    func testLifetimeStaysUnlessRefunded() {
        XCTAssertTrue(live(.nonConsumable))
        XCTAssertFalse(live(.nonConsumable, revoked: true))
    }

    func testSubscriptionFollowsItsStatus() {
        XCTAssertTrue(live(.autoRenewable, expiresIn: 60, state: .subscribed))
        XCTAssertTrue(live(.autoRenewable, expiresIn: -60, state: .inGracePeriod))
        // 만료일이 남아 보여도 상태가 끝났다고 하면 닫는다.
        for ended: Product.SubscriptionInfo.RenewalState in [.expired, .revoked, .inBillingRetryPeriod] {
            XCTAssertFalse(live(.autoRenewable, expiresIn: 60, state: ended))
        }
        XCTAssertFalse(live(.autoRenewable, revoked: true, expiresIn: 60, state: .subscribed))
        XCTAssertFalse(live(.autoRenewable, upgraded: true, expiresIn: 60, state: .subscribed))
    }

    func testOfflineSubscriptionUsesExpiryDate() {
        XCTAssertTrue(live(.autoRenewable, expiresIn: 60))
        XCTAssertFalse(live(.autoRenewable, expiresIn: -60))
        XCTAssertFalse(live(.autoRenewable))
    }

    func testConsumablesOpenNothing() {
        XCTAssertFalse(live(.consumable))
        XCTAssertFalse(live(.nonRenewable))
    }
}
#endif
