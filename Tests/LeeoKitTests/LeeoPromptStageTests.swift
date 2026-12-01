import XCTest
@testable import LeeoKit

/// 앱이 먼저 꺼내는 것은 한 번에 하나 — 묻는 것은 켤 때 하나까지.
@MainActor
final class LeeoPromptStageTests: XCTestCase {
    func testOnlyOneAtATime() {
        let stage = LeeoPromptStage()
        XCTAssertTrue(stage.begin("reply", .notice))
        XCTAssertFalse(stage.begin("update", .notice))
        XCTAssertFalse(stage.begin("voice.notPaid", .ask))
        stage.end("reply")
        XCTAssertTrue(stage.begin("update", .notice))
    }

    func testOneAskPerLaunch() {
        let stage = LeeoPromptStage()
        XCTAssertTrue(stage.begin("satisfaction", .ask))
        stage.end("satisfaction")
        XCTAssertFalse(stage.begin("crossPromo", .ask))
        // 소식은 한도에 들지 않는다.
        XCTAssertTrue(stage.begin("reply", .notice))
        stage.end("reply")
        stage.reset()
        XCTAssertTrue(stage.begin("crossPromo", .ask))
    }

    func testOnlyHolderReleases() {
        let stage = LeeoPromptStage()
        XCTAssertTrue(stage.begin("update", .notice))
        stage.end("reply")
        XCTAssertEqual(stage.showing, "update")
    }
}
