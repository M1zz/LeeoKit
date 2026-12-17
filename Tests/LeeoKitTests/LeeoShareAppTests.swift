import XCTest
@testable import LeeoKit

final class LeeoShareAppTests: XCTestCase {

    /// 친구에게 간 링크도 다른 자리와 똑같이 세어져야 한다.
    func test_친구에게_보내는_링크에_꼬리표가_붙는다() throws {
        let url = try XCTUnwrap(LeeoShareText.appStoreURL(appStoreID: "123"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertEqual(url.path, "/app/id123")
        XCTAssertEqual(items.first { $0.name == "ct" }?.value?.hasSuffix("-friend"), true)
    }

    func test_스토어에_없는_앱은_링크가_없다() {
        XCTAssertNil(LeeoShareText.appStoreURL(appStoreID: nil))
        XCTAssertNil(LeeoShareText.appStoreURL(appStoreID: ""))
    }
}
