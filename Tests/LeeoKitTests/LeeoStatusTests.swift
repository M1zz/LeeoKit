import XCTest
@testable import LeeoKit

final class LeeoStatusTests: XCTestCase {
    func testNetworkErrorsBecomeOffline() {
        XCTAssertEqual(LeeoStatus(error: URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(LeeoStatus(error: URLError(.networkConnectionLost)), .offline)
        XCTAssertEqual(LeeoStatus(error: NSError(domain: "CKErrorDomain", code: 3)), .offline)
    }

    func testOtherErrorsAreFailures() {
        XCTAssertEqual(LeeoStatus(error: URLError(.badServerResponse)), .failed())
        XCTAssertEqual(LeeoStatus(error: NSError(domain: "CKErrorDomain", code: 9)), .failed())
    }

    /// 끊긴 것을 알면 실패는 오프라인으로 보인다. 다른 상태는 그대로.
    func testFailureShowsAsOfflineWhenDisconnected() {
        XCTAssertEqual(LeeoStatus.failed("서버 오류").resolved(online: false), .offline)
        XCTAssertEqual(LeeoStatus.failed("서버 오류").resolved(online: true), .failed("서버 오류"))
        XCTAssertEqual(LeeoStatus.loading().resolved(online: false), .loading())
        XCTAssertEqual(LeeoStatus.empty(title: "없음").resolved(online: false), .empty(title: "없음"))
    }
}

extension LeeoStatusTests {
    func testOnlyFailuresCanBeRetried() {
        XCTAssertTrue(LeeoStatus.failed().canRetry)
        XCTAssertTrue(LeeoStatus.offline.canRetry)
        XCTAssertFalse(LeeoStatus.loading().canRetry)
        XCTAssertFalse(LeeoStatus.empty(title: "없음").canRetry)
    }
}
