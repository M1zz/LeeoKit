#if canImport(StoreKit)
import Foundation
import StoreKit
import XCTest
@testable import LeeoKit

/// 결제 오류가 통계에서 '무슨 오류' 인지 갈리는가.
@available(iOS 16.0, macOS 13.0, watchOS 9.0, *)
final class LeeoPurchaseFailureTests: XCTestCase {
    @MainActor
    func testStoreKitErrorKeepsCaseName() {
        XCTAssertEqual(LeeoStore.failureReason(StoreKitError.networkError(URLError(.notConnectedToInternet))), "error.networkError")
        XCTAssertEqual(LeeoStore.failureReason(StoreKitError.notAvailableInStorefront), "error.notAvailableInStorefront")
        XCTAssertEqual(LeeoStore.failureReason(Product.PurchaseError.productUnavailable), "error.productUnavailable")
    }

    @MainActor
    func testOtherErrorKeepsDomainAndCode() {
        XCTAssertEqual(LeeoStore.failureReason(NSError(domain: "SKErrorDomain", code: 2)), "error.SKErrorDomain2")
        XCTAssertEqual(LeeoStore.failureReason(NSError(domain: "ASDErrorDomain", code: 500)), "error.ASDErrorDomain500")
    }
}
#endif
