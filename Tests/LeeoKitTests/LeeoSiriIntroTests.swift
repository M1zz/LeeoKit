//
//  LeeoSiriIntroTests.swift
//  LeeoKitTests
//
//  Siri 소개 카드: 두 번째 실행부터, 본 적 없는 단축어가 있을 때만 한 번.
//

import XCTest
@testable import LeeoKit

final class LeeoSiriIntroTests: XCTestCase {

    private func shortcut(_ id: String) -> LeeoAppShortcut {
        LeeoAppShortcut(id: id, titleKey: id, phraseKeys: [], systemImageName: nil)
    }

    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "LeeoSiriIntroTests-\(UUID().uuidString)")
    }

    func testFirstLaunchWaitsForOnboarding() {
        XCTAssertFalse(LeeoSiriIntro.shouldShow(launchCount: 1, unseen: [shortcut("A")]))
        XCTAssertTrue(LeeoSiriIntro.shouldShow(launchCount: 2, unseen: [shortcut("A")]))
    }

    func testNothingNewShowsNothing() {
        XCTAssertFalse(LeeoSiriIntro.shouldShow(launchCount: 9, unseen: []))
    }

    func testShownOnceThenOnlyNewOnes() {
        let before = [shortcut("Start"), shortcut("Stop")]
        XCTAssertEqual(LeeoSiriIntro.unseen(before, seen: LeeoSiriIntro.seen(in: defaults)).map(\.id), ["Start", "Stop"])
        LeeoSiriIntro.markSeen(before, in: defaults)
        XCTAssertTrue(LeeoSiriIntro.unseen(before, seen: LeeoSiriIntro.seen(in: defaults)).isEmpty)

        // 업데이트로 하나가 늘면 그것만, 앱이 정한 순서로
        let after = [shortcut("TimeLeft"), shortcut("Start"), shortcut("Stop")]
        XCTAssertEqual(LeeoSiriIntro.unseen(after, seen: LeeoSiriIntro.seen(in: defaults)).map(\.id), ["TimeLeft"])
    }
}
