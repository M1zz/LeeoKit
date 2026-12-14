import XCTest
@testable import LeeoKit

final class LeeoPlatformTests: XCTestCase {
    func testIPadModelIsIPadOS() {
        XCTAssertEqual(LeeoPlatform.name(forModel: "iPad13,1"), "iPadOS")
    }

    func testIPhoneModelIsIOS() {
        XCTAssertEqual(LeeoPlatform.name(forModel: "iPhone17,2"), "iOS")
        XCTAssertEqual(LeeoPlatform.name(forModel: ""), "iOS")
    }
}
