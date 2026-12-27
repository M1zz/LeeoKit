//
//  LeeoInterviewTests.swift
//  LeeoKitTests
//
//  인터뷰 설문은 오래 쓴 사람에게, 설치마다 딱 한 번. 새로 온 사람에게 뜨거나 두 번 뜨면 그 앱의 모든 사용자가 귀찮다.
//

import XCTest
@testable import LeeoKit

final class LeeoInterviewTests: XCTestCase {

    private var suite: String!
    private var engagement: LeeoEngagement!
    private let day: TimeInterval = 86_400

    override func setUp() {
        suite = "leeo.interview.tests.\(UUID().uuidString)"
        engagement = LeeoEngagement(suiteName: suite)
        installed(daysAgo: 10)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func installed(daysAgo: Double) {
        UserDefaults(suiteName: suite)!.set(Date().addingTimeInterval(-daysAgo * day), forKey: "leeo.engagement.installDate")
    }

    private func use(launches: Int = 0, coreActions: Int = 0) {
        for _ in 0..<launches { engagement.registerLaunch() }
        for _ in 0..<coreActions { engagement.registerCoreAction() }
    }

    private func shouldAsk(_ config: LeeoInterviewConfig = LeeoInterviewConfig()) -> Bool {
        LeeoInterview.shouldAsk(config: config, engagement: engagement, forced: false)
    }

    func testLongTimeUserWithThreeCoreActionsIsAsked() {
        use(launches: 2, coreActions: 3)
        XCTAssertTrue(shouldAsk())
    }

    func testTooFewCoreActionsIsNotAsked() {
        use(launches: 20, coreActions: 2)
        XCTAssertFalse(shouldAsk(), "핵심 행동을 세는 앱이면 실행 수로 대신하지 않는다")
    }

    func testNewUserIsNotAsked() {
        installed(daysAgo: 3)
        use(launches: 10, coreActions: 10)
        XCTAssertFalse(shouldAsk())
    }

    func testAppWithoutCoreActionFallsBackToLaunches() {
        use(launches: 4)
        XCTAssertFalse(shouldAsk())
        use(launches: 1)
        XCTAssertTrue(shouldAsk())
    }

    func testAskedOnlyOnceEvenAcrossVersions() {
        use(coreActions: 3)
        XCTAssertTrue(shouldAsk())
        LeeoInterview.markShown(engagement: engagement)
        XCTAssertFalse(shouldAsk())
        use(launches: 50, coreActions: 50)
        XCTAssertFalse(shouldAsk(), "닫아도, 버전이 바뀌어도 다시 묻지 않는다 — 기록에 버전이 없다")
    }

    func testDisabledInSpecIsNotAsked() {
        use(coreActions: 5)
        XCTAssertFalse(shouldAsk(.off))
    }

    func testForcedIgnoresEverything() {
        installed(daysAgo: 0)
        LeeoInterview.markShown(engagement: engagement)
        XCTAssertTrue(LeeoInterview.shouldAsk(config: .off, engagement: engagement, forced: true))
    }

    func testCoreActionThroughAnalyticsCenterIsCounted() {
        let before = LeeoEngagement.shared.coreActionCount
        LeeoAnalyticsCenter.track(.coreAction("save"))
        LeeoAnalyticsCenter.track(.custom(name: "restaurant_saved:map", parameters: [:]))
        XCTAssertEqual(LeeoEngagement.shared.coreActionCount, before + 1)
    }

    func testContactMakesItAnInterview() {
        XCTAssertEqual(LeeoInterview.recordType(contact: "  "), "survey")
        XCTAssertEqual(LeeoInterview.recordType(contact: "me@example.com"), "interview")
    }

    func testContextLinesCarryUntranslatedSource() {
        use(launches: 6, coreActions: 4)
        let lines = LeeoInterview.contextLines(source: .friend, engagement: engagement)
        XCTAssertEqual(lines.first, "알게 된 곳: friend")
        XCTAssertTrue(lines.contains("핵심 행동: 4"))
    }

    func testContextLinesCarryUseChoice() {
        let lines = LeeoInterview.contextLines(source: nil, use: LeeoChoice(id: "wishlist", title: "가고 싶은 곳"),
                                               engagement: engagement)
        XCTAssertTrue(lines.contains("고른 것: wishlist"))
    }

    // MARK: 연락 방법

    func testChannelsPutRegionMessengerRightAfterEmail() {
        XCTAssertEqual(LeeoInterviewChannel.ordered(region: "KR").prefix(2), [.email, .kakao])
        XCTAssertEqual(LeeoInterviewChannel.ordered(region: "JP").prefix(2), [.email, .line])
        XCTAssertEqual(LeeoInterviewChannel.ordered(region: "CN").prefix(2), [.email, .wechat])
        for region in ["KR", "US", nil] {
            let list = LeeoInterviewChannel.ordered(region: region)
            XCTAssertEqual(Set(list), Set(LeeoInterviewChannel.allCases), "\(region ?? "nil") 에 빠진 방법")
            XCTAssertEqual(list.count, LeeoInterviewChannel.allCases.count)
            XCTAssertEqual(list.last, .other)
        }
    }

    func testMessengerContactNamesThePlatform() {
        XCTAssertEqual(LeeoInterviewChannel.kakao.contact("  leeo  "), "KakaoTalk: leeo")
        XCTAssertEqual(LeeoInterviewChannel.email.contact("a@b.com"), "a@b.com")
        XCTAssertEqual(LeeoInterviewChannel.whatsapp.contact("   "), "")
    }

    func testRewardIsOfferedByDefaultAndCanBeTurnedOff() {
        XCTAssertTrue(LeeoInterviewConfig().offersReward)
        XCTAssertFalse(LeeoInterviewConfig(offersReward: false).offersReward)
    }
}
