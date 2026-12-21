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

    /// 온보딩 · 업데이트 소식처럼 앱이 띄운 화면이 섰으면 그 실행에는 묻지 않는다 — 닫힌 뒤에도.
    func testNoAskInLaunchWithAppScreen() {
        let stage = LeeoPromptStage()
        var presenting = true
        stage.isAppPresenting = { presenting }
        XCTAssertFalse(stage.begin("voice.useful", .ask))
        presenting = false
        XCTAssertFalse(stage.begin("voice.useful", .ask))
        // 소식은 겹치지만 않으면 된다.
        XCTAssertTrue(stage.begin("reply", .notice))
        stage.end("reply")
        stage.reset()
        XCTAssertTrue(stage.begin("voice.useful", .ask))
    }

    /// 화면을 갈아 끼우는 온보딩은 앱이 알린다.
    func testQuietAsks() {
        let stage = LeeoPromptStage()
        stage.isAppPresenting = { false }
        stage.quietAsks()
        XCTAssertFalse(stage.begin("satisfaction", .ask))
    }
}
