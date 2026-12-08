import XCTest
import SwiftUI
@testable import LeeoKit

final class LeeoFontTests: XCTestCase {
    func testNearestStyle() {
        XCTAssertEqual(LeeoScaledFont.nearestStyle(to: 17), .body)
        XCTAssertEqual(LeeoScaledFont.nearestStyle(to: 14), .footnote)
        XCTAssertEqual(LeeoScaledFont.nearestStyle(to: 30), .title)
        XCTAssertEqual(LeeoScaledFont.nearestStyle(to: 60), .largeTitle)
        XCTAssertEqual(LeeoScaledFont.nearestStyle(to: 9), .caption2)
    }
}
