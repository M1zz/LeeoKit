import XCTest
@testable import LeeoKit

final class LeeoCameraTests: XCTestCase {
    func testStaggerStaysUnderOneSecond() {
        XCTAssertEqual(LeeoCamera.staggerDelay(order: 0), 0)
        XCTAssertEqual(LeeoCamera.staggerDelay(order: 2), 0.14, accuracy: 0.0001)
        XCTAssertEqual(LeeoCamera.staggerDelay(order: 50), LeeoCamera.staggerDelay(order: 8))
        XCTAssertEqual(LeeoCamera.staggerDelay(order: -3), 0)
        XCTAssertLessThan(LeeoCamera.staggerDelay(order: 50) + 0.5, 1.1)
    }

    func testPanComesFromTheSideOfTheNewIndex() {
        XCTAssertGreaterThan(LeeoCamera.panOffset(from: 0, to: 2), 0)
        XCTAssertLessThan(LeeoCamera.panOffset(from: 2, to: 1), 0)
        XCTAssertEqual(LeeoCamera.panOffset(from: 1, to: 1), 0)
    }

    func testPanFlipsInRightToLeftLayout() {
        XCTAssertLessThan(LeeoCamera.panOffset(from: 0, to: 2, rightToLeft: true), 0)
        XCTAssertGreaterThan(LeeoCamera.panOffset(from: 2, to: 1, rightToLeft: true), 0)
        XCTAssertEqual(LeeoCamera.panOffset(from: 1, to: 1, rightToLeft: true), 0)
    }
}
