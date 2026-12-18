//
//  LeeoCrashLoopGuardTests.swift
//  LeeoKitTests
//
//  크래시 루프 가드: 순수 전이 규칙과, 저장소를 붙였을 때 "프로세스가 바뀌며 죽는" 흐름.
//  서로 다른 프로세스는 세션 값을 바꿔 흉내 낸다. 각 테스트는 고유 suite 를 쓴다.
//

import XCTest
#if canImport(UIKit)
import UIKit
#endif
@testable import LeeoCore
@testable import LeeoKit

final class LeeoCrashLoopGuardTests: XCTestCase {
    private var suite: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suite = "leeo.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        super.tearDown()
    }

    /// 새 프로세스 하나 = 새 세션 값을 가진 가드 하나.
    private func process(_ session: String, threshold: Int = 2) -> LeeoCrashLoopGuard {
        LeeoCrashLoopGuard(name: "keyboard", defaults: defaults,
                           threshold: threshold, survivalDelay: 0, session: session)
    }

    // MARK: - 순수 규칙

    func testPolicyDoesNotCountMarkerLeftByAnotherBuild() {
        // 빌드 12 가 켜진 채 업데이트(빌드 13)로 끝났다 — 죽은 것이 아니다.
        let left = LeeoCrashLoopState(inFlightSession: "A", inFlightBuild: "12")
        let updated = LeeoCrashLoopPolicy.begin(left, session: "B", build: "13", threshold: 1)
        XCTAssertEqual(updated.state.unreportedIncomplete, 0)
        XCTAssertFalse(updated.safeMode)
        XCTAssertEqual(updated.state.inFlightBuild, "13")
        // 같은 빌드에서 남은 표식은 여전히 센다.
        let crashed = LeeoCrashLoopPolicy.begin(updated.state, session: "C", build: "13", threshold: 1)
        XCTAssertEqual(crashed.state.unreportedIncomplete, 1)
        XCTAssertTrue(crashed.safeMode)
    }

    func testGuardIgnoresReinstallBetweenProcesses() {
        _ = LeeoCrashLoopGuard(name: "keyboard", defaults: defaults, threshold: 1, survivalDelay: 0,
                               session: "A", build: "7").beginLaunch()
        let next = LeeoCrashLoopGuard(name: "keyboard", defaults: defaults, threshold: 1, survivalDelay: 0,
                                      session: "B", build: "8")
        XCTAssertFalse(next.beginLaunch())
        XCTAssertEqual(next.unreportedIncompleteLaunches, 0)
    }

    func testPolicyCountsOnlyAnotherSessionsMarker() {
        var s = LeeoCrashLoopState()
        var r = LeeoCrashLoopPolicy.begin(s, session: "A", threshold: 2)
        XCTAssertFalse(r.safeMode)
        XCTAssertEqual(r.state.consecutiveIncomplete, 0, "첫 실행은 셀 것이 없다")
        s = r.state

        r = LeeoCrashLoopPolicy.begin(s, session: "A", threshold: 2)
        XCTAssertEqual(r.state.consecutiveIncomplete, 0, "같은 프로세스의 재호출은 죽음이 아니다")

        r = LeeoCrashLoopPolicy.begin(s, session: "B", threshold: 2)
        XCTAssertEqual(r.state.consecutiveIncomplete, 1, "다른 세션의 표식이 남았다 = 직전 실행이 못 끝났다")
        XCTAssertEqual(r.state.unreportedIncomplete, 1)
        XCTAssertEqual(r.state.inFlightSession, "B")
    }

    func testPolicySucceedClearsStreakButKeepsUnreported() {
        let s = LeeoCrashLoopState(inFlightSession: "B", consecutiveIncomplete: 3, unreportedIncomplete: 3)
        let n = LeeoCrashLoopPolicy.succeed(s, session: "B")
        XCTAssertNil(n.inFlightSession)
        XCTAssertEqual(n.consecutiveIncomplete, 0)
        XCTAssertEqual(n.unreportedIncomplete, 3, "보고 몫은 보낼 때만 준다")
    }

    func testPolicySucceedLeavesOtherSessionsMarker() {
        let s = LeeoCrashLoopState(inFlightSession: "C", consecutiveIncomplete: 1)
        let n = LeeoCrashLoopPolicy.succeed(s, session: "B")
        XCTAssertEqual(n.inFlightSession, "C", "그 사이 켜는 중인 다른 프로세스의 표식은 남긴다")
        XCTAssertEqual(n.consecutiveIncomplete, 0)
    }

    // MARK: - 저장소를 붙인 흐름

    func testConsecutiveFailuresEnterSafeMode() {
        XCTAssertFalse(process("1").beginLaunch())            // 죽음 (표식 남김)
        XCTAssertFalse(process("2").beginLaunch(), "한 번은 사고일 수 있다")  // 또 죽음
        let third = process("3")
        XCTAssertTrue(third.beginLaunch(), "연속 2회면 세이프 모드")
        XCTAssertTrue(third.isInSafeMode)
        XCTAssertEqual(third.consecutiveIncompleteLaunches, 2)
        XCTAssertEqual(third.unreportedIncompleteLaunches, 2)
    }

    func testSuccessClearsAndSafeModeExpiresNextLaunch() {
        process("1").beginLaunch()
        process("2").beginLaunch()
        let safe = process("3")
        XCTAssertTrue(safe.beginLaunch())
        safe.markLaunchSucceeded()
        XCTAssertTrue(safe.isInSafeMode, "이 프로세스 안에서는 화면을 도중에 바꾸지 않는다")
        XCTAssertEqual(safe.consecutiveIncompleteLaunches, 0)

        let next = process("4")
        XCTAssertFalse(next.beginLaunch(), "세이프 모드로 무사히 떴으면 다음은 평소대로")
        XCTAssertFalse(next.isInSafeMode)
    }

    func testNormalLaunchesNeverCount() {
        for i in 0..<5 {
            let g = process("\(i)")
            XCTAssertFalse(g.beginLaunch())
            g.markLaunchSucceeded()
        }
        XCTAssertEqual(process("x").consecutiveIncompleteLaunches, 0)
        XCTAssertEqual(process("x").unreportedIncompleteLaunches, 0)
    }

    func testPrewarmJudgesButLeavesNoMarkerUntilRealLaunch() {
        process("1").beginLaunch()   // 죽음
        let warm = LeeoCrashLoopGuard(name: "keyboard", defaults: defaults, threshold: 1,
                                      survivalDelay: 0, session: "2", isPrewarm: true)
        XCTAssertTrue(warm.beginLaunch(), "판정은 지금 한다")
        XCTAssertEqual(warm.consecutiveIncompleteLaunches, 0, "버려질 수 있는 실행이라 아직 세지 않는다")

        // 쓰이지 않고 버려졌다 → 다음 실행이 세는 것은 처음 죽은 한 번뿐이다.
        let next = process("3")
        next.beginLaunch()
        XCTAssertEqual(next.consecutiveIncompleteLaunches, 1)
    }

    func testPrewarmCountsOnceItReallyLaunches() {
        process("1").beginLaunch()   // 죽음
        let warm = LeeoCrashLoopGuard(name: "keyboard", defaults: defaults, threshold: 2,
                                      survivalDelay: 0, session: "2", isPrewarm: true)
        warm.beginLaunch()
        warm.commitLaunch()          // didFinishLaunching
        XCTAssertEqual(warm.consecutiveIncompleteLaunches, 1)
        process("3").beginLaunch()   // 실제로 켜진 뒤 죽은 것은 센다
        XCTAssertEqual(process("4").consecutiveIncompleteLaunches, 2)
    }

    #if canImport(UIKit)
    func testGoingToBackgroundIsNotADeath() {
        let g = process("1")
        g.beginLaunch()
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        let next = process("2")
        XCTAssertFalse(next.beginLaunch())
        XCTAssertEqual(next.unreportedIncompleteLaunches, 0, "내린 뒤 시스템이 정리한 것은 죽은 것이 아니다")
    }
    #endif

    /// 화면 없이 뒤에서 깨운 실행(Siri · 조용한 알림)은 표식을 걷는다. 시스템이 정리해도 죽은 게 아니다.
    func testBackgroundLaunchIsNotADeath() {
        let bg = process("1")
        bg.beginLaunch()
        bg.withdrawLaunch()          // didFinishLaunching, applicationState == .background
        let next = process("2")
        XCTAssertFalse(next.beginLaunch())
        XCTAssertEqual(next.unreportedIncompleteLaunches, 0)
    }

    /// 걷어도 직전의 진짜 죽음은 지우지 않고, 앞으로 나온 뒤 죽으면 다시 센다.
    func testBackgroundLaunchKeepsStreakAndCountsAfterForeground() {
        process("1").beginLaunch()   // 죽음
        let bg = process("2")
        bg.beginLaunch()
        XCTAssertEqual(bg.consecutiveIncompleteLaunches, 1)
        bg.withdrawLaunch()
        XCTAssertEqual(bg.consecutiveIncompleteLaunches, 1, "직전 죽음은 사실이다")
        bg.commitLaunch()            // willEnterForeground — 같은 세션이라 두 번 세지 않는다
        XCTAssertEqual(bg.consecutiveIncompleteLaunches, 1)
        XCTAssertEqual(process("3").consecutiveIncompleteLaunches, 1)
        let next = process("4")
        next.beginLaunch()           // 앞으로 나온 뒤 죽은 것은 센다
        XCTAssertEqual(next.consecutiveIncompleteLaunches, 2)
    }

    func testThresholdIsConfigurable() {
        XCTAssertFalse(process("1", threshold: 1).beginLaunch())
        XCTAssertTrue(process("2", threshold: 1).beginLaunch(), "문턱 1 이면 한 번 죽고 바로 세이프 모드")

        let other = UserDefaults(suiteName: suite + ".3")!
        defer { other.removePersistentDomain(forName: suite + ".3") }
        func p(_ s: String) -> LeeoCrashLoopGuard {
            LeeoCrashLoopGuard(name: "share", defaults: other, threshold: 3, survivalDelay: 0, session: s)
        }
        XCTAssertFalse(p("1").beginLaunch())
        XCTAssertFalse(p("2").beginLaunch())
        XCTAssertFalse(p("3").beginLaunch())
        XCTAssertTrue(p("4").beginLaunch(), "문턱 3 이면 세 번째 실패 뒤에 세이프 모드")
    }

    func testNamesAreIsolated() {
        LeeoCrashLoopGuard(name: "keyboard", defaults: defaults, threshold: 2, survivalDelay: 0, session: "1").beginLaunch()
        let share = LeeoCrashLoopGuard(name: "share", defaults: defaults, threshold: 2, survivalDelay: 0, session: "2")
        share.beginLaunch()
        XCTAssertEqual(share.consecutiveIncompleteLaunches, 0, "다른 이름의 표식은 내 실패가 아니다")
    }

    func testTakeUnreportedAndReset() {
        process("1").beginLaunch()
        let g = process("2")
        g.beginLaunch()
        XCTAssertEqual(g.takeUnreportedIncompleteLaunches(), 1)
        XCTAssertEqual(g.unreportedIncompleteLaunches, 0)
        XCTAssertEqual(g.consecutiveIncompleteLaunches, 1, "가져가도 연속 횟수는 그대로")

        process("3").beginLaunch()
        g.reset()
        XCTAssertEqual(g.consecutiveIncompleteLaunches, 0)
        XCTAssertFalse(g.isInSafeMode)
        XCTAssertFalse(process("4").beginLaunch(), "초기화 뒤에는 표식도 없다")
    }

    // MARK: - 3.91: 사용자가 본 실행만 센다

    #if canImport(UIKit)
    /// 뒤에서 깨워진 프로세스는 화면이 뜨기 전에 "내렸다"를 한 번 받는다. 그 뒤 사용자가 열었다 내린 것도
    /// 들어야 한다 — 한 번만 듣던 3.90 까지는 여기서 표식이 남아 다음 실행이 끊김으로 셌다.
    func testOpeningAWokenProcessThenLeavingIsNotADeath() {
        let g = process("1")
        g.beginLaunch()
        g.withdrawLaunch()                       // didFinishLaunching, 뒤에서 깨움
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        g.commitLaunch(stage: "woken")           // 한참 뒤 사용자가 엶
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        let next = process("2")
        XCTAssertFalse(next.beginLaunch())
        XCTAssertEqual(next.unreportedIncompleteLaunches, 0, "열었다 내린 뒤 정리된 것은 죽은 것이 아니다")
    }
    #endif

    /// 옛 규칙이 쌓아 둔 횟수는 새 버전 이름으로 보내지 않는다.
    func testRecordsOfOlderRulesAreDiscardedOnce() {
        defaults.set("old", forKey: "leeo.crashloop.keyboard.session")
        defaults.set(2, forKey: "leeo.crashloop.keyboard.consecutive")
        defaults.set(5, forKey: "leeo.crashloop.keyboard.unreported")
        let g = process("1")
        XCTAssertEqual(g.unreportedIncompleteLaunches, 0)
        XCTAssertFalse(g.beginLaunch(), "옛 표식도 세지 않는다")
        // 새 규칙으로 센 것은 다음 가드가 버리지 않는다.
        let next = process("2")
        next.beginLaunch()
        XCTAssertEqual(process("3").unreportedIncompleteLaunches, 1)
    }

    /// 죽은 실행이 어디까지 갔는지 이벤트 이름에 실린다.
    func testReportNamesTheStageTheDeadLaunchReached() async {
        process("1").commitLaunch(stage: "front")   // 앞으로 나온 뒤 죽음
        let g = process("2")
        g.beginLaunch()
        var sent: [String] = []
        await g.reportIncompleteLaunches(using: { sent.append($0); return true })
        XCTAssertEqual(sent, ["launch_incomplete:keyboard-front"])
        g.markLaunchSucceeded()

        process("3").beginLaunch()                  // 켜는 중에 죽음 → 단계 없음
        let after = process("4")
        after.beginLaunch()
        sent = []
        await after.reportIncompleteLaunches(using: { sent.append($0); return true })
        XCTAssertEqual(sent, ["launch_incomplete:keyboard"])
    }

    /// 보고가 겹쳐도 한 번만 나간다(첫 화면의 onAppear 는 여러 번 불린다).
    func testOverlappingReportsSendOnce() async {
        process("1").beginLaunch()
        let g = process("2")
        g.beginLaunch()
        var inner = -1
        let outer = await g.reportIncompleteLaunches(using: { _ in
            inner = await g.reportIncompleteLaunches(using: { _ in true })
            return true
        })
        XCTAssertEqual(outer, 1)
        XCTAssertEqual(inner, 0)
        XCTAssertEqual(g.unreportedIncompleteLaunches, 0)
    }
}
