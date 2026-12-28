//
//  LeeoVoiceTests.swift
//  LeeoKitTests
//
//  한 문장 의견을 언제 누구에게 묻는가. 너무 자주 묻는 버그는 모든 앱 사용자를 동시에 귀찮게 한다.
//

import XCTest
@testable import LeeoKit

final class LeeoVoiceTests: XCTestCase {

    private var suite: String!
    private var engagement: LeeoEngagement!
    private let day: TimeInterval = 86_400

    override func setUp() {
        suite = "leeo.voice.tests.\(UUID().uuidString)"
        engagement = LeeoEngagement(suiteName: suite)
        // 열흘 전에 설치했다.
        UserDefaults(suiteName: suite)!.set(Date().addingTimeInterval(-10 * day), forKey: "leeo.engagement.installDate")
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func use(launches: Int, events: Int) {
        for _ in 0..<launches { engagement.registerLaunch() }
        for _ in 0..<events { engagement.registerSignificantEvent() }
    }

    func testNewUserIsNotAsked() {
        use(launches: 2, events: 5)
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement))
    }

    func testEngagedUserGetsUsefulFirst() {
        use(launches: 5, events: 3)
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement), .useful)
    }

    func testAppWithoutEventsAsksAfterManyLaunches() {
        use(launches: 9, events: 0)
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement))
        use(launches: 1, events: 0)
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement), .useful)
    }

    func testWaitsDaysAndNewEventsThenRotates() {
        use(launches: 5, events: 3)
        let now = Date()
        LeeoVoice.markShown(.useful, engagement: engagement, now: now)
        // 바로 다음에는 묻지 않는다.
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement, now: now.addingTimeInterval(day)))
        // 닷새가 지나도 새로 해낸 일이 없으면 묻지 않는다.
        let later = now.addingTimeInterval(6 * day)
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement, now: later))
        use(launches: 0, events: 2)
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement, now: later), .unmet)
        LeeoVoice.markShown(.unmet, engagement: engagement, now: later)
        use(launches: 0, events: 2)
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement, now: later.addingTimeInterval(6 * day)), .wish)
    }

    /// 아쉬운 점은 "많아요" 한마디로 끝나기 쉽다 — 이 질문만 하나를 짚어 달라는 안내를 따로 쓴다.
    func testUnmetAsksForOneThing() {
        XCTAssertNotEqual(LeeoVoiceQuestion.unmet.placeholder, LeeoVoiceQuestion.wish.placeholder)
        XCTAssertEqual(LeeoVoiceQuestion.useful.placeholder, LeeoVoiceQuestion.wish.placeholder)
    }

    /// 앱이 빠지면 "당신이 못 해낸 일" 로 읽힌다 — 중국어 사용자가 자기 생활을 묻는 줄 알았다. 모든 언어의 질문에 앱이 나와야 한다.
    func testUsefulAndUnmetNameTheAppInEveryLanguage() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/LeeoKit/Resources/Localizable.xcstrings").standardizedFileURL
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: [String: Any]])
        let appWords = ["app", "aplik", "앱", "アプリ", "แอป", "تطبيق", "εφαρμογή", "приложени", "sovellu", "uygulama", "ứng dụng"]
        for key in ["요즘 이 앱이 가장 쓸모 있었던 순간은 언제였나요?", "이 앱에서 기대했는데 안 돼서 가장 아쉬웠던 건 무엇인가요?"] {
            let languages = try XCTUnwrap(strings[key]?["localizations"] as? [String: [String: Any]], key)
            XCTAssertEqual(languages.count, 24, key)
            for (language, entry) in languages {
                let value = try XCTUnwrap((entry["stringUnit"] as? [String: Any])?["value"] as? String).lowercased()
                XCTAssertTrue(appWords.contains { value.contains($0) }, "\(language): \(value)")
            }
        }
    }

    /// 답장에 답하면 허브가 원래 의견을 찾을 줄이 붙는다.
    func testAnswerCarriesOriginalFeedback() {
        let item = LeeoSentFeedback(id: "abc", type: "voice.unmet", excerpt: "很多", sentAt: Date())
        XCTAssertEqual(LeeoFeedbackLedger.answerLines(for: item), ["답장에 답함: abc", "원래 의견: 很多"])
    }

    func testNotRightAfterReviewPrompt() {
        use(launches: 5, events: 3)
        LeeoReviewRequest.markRequested(engagement: engagement)
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement))
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement, now: Date().addingTimeInterval(3 * day)), .useful)
    }

    func testRepeatedSkipsGoQuietForAMonth() {
        use(launches: 5, events: 3)
        let now = Date()
        for _ in 0..<3 { LeeoVoice.markSkipped(engagement: engagement, now: now) }
        XCTAssertNil(LeeoVoice.nextQuestion(engagement: engagement, now: now.addingTimeInterval(20 * day)))
        XCTAssertNotNil(LeeoVoice.nextQuestion(engagement: engagement, now: now.addingTimeInterval(31 * day)))
    }

    func testQuestionTypesStayStable() {
        // 허브가 이 값으로 묶는다 — 바뀌면 지난 답과 새 답이 갈라진다.
        XCTAssertEqual(LeeoVoiceQuestion.allCases.map(\.rawValue), ["voice.useful", "voice.unmet", "voice.wish", "voice.notPaid"])
        XCTAssertEqual(LeeoVoiceQuestion.rotation, [.useful, .unmet, .wish])
    }

    // MARK: - 유료를 안 산 이유

    func testNotPaidAskedOnlyToEngagedFreeUsers() {
        use(launches: 5, events: 3)
        XCTAssertTrue(LeeoVoice.shouldAskNotPaid(isPaid: false, engagement: engagement))
        XCTAssertFalse(LeeoVoice.shouldAskNotPaid(isPaid: true, engagement: engagement))
        XCTAssertFalse(LeeoVoice.shouldAskNotPaid(isPaid: nil, engagement: engagement))
    }

    func testNotPaidNeedsSuccessMoments() {
        use(launches: 20, events: 2)
        XCTAssertFalse(LeeoVoice.shouldAskNotPaid(isPaid: false, engagement: engagement))
    }

    func testNotPaidIsRareAndCapped() {
        use(launches: 5, events: 3)
        var now = Date()
        for _ in 0..<3 {
            XCTAssertTrue(LeeoVoice.shouldAskNotPaid(isPaid: false, engagement: engagement, now: now))
            LeeoVoice.markShown(.notPaid, engagement: engagement, now: now)
            XCTAssertFalse(LeeoVoice.shouldAskNotPaid(isPaid: false, engagement: engagement, now: now.addingTimeInterval(30 * day)))
            now = now.addingTimeInterval(46 * day)
        }
        XCTAssertFalse(LeeoVoice.shouldAskNotPaid(isPaid: false, engagement: engagement, now: now))
    }

    func testNotPaidLeavesRotationAlone() {
        use(launches: 5, events: 3)
        LeeoVoice.markShown(.notPaid, engagement: engagement)
        XCTAssertEqual(LeeoVoice.nextQuestion(engagement: engagement), .useful)
    }

    // MARK: - 함께 보내는 사정 (허브가 이 줄 이름을 읽는다)

    func testUsefulAnswerCarriesLevelInstallDaysAndPaid() {
        let lines = LeeoVoice.contextLines(question: .useful, usefulness: 3, daysSinceInstall: 12, isPaid: true)
        XCTAssertEqual(lines, ["질문: useful", "쓸모: 3/3", "설치: 12일", "유료: 예"])
    }

    func testOtherQuestionsNeverCarryUsefulness() {
        let lines = LeeoVoice.contextLines(question: .wish, usefulness: 2, daysSinceInstall: 0, isPaid: false)
        XCTAssertEqual(lines, ["질문: wish", "설치: 0일", "유료: 아니오"])
    }

    func testNoPaywallMeansNoPaidLineAndBadLevelIsDropped() {
        let lines = LeeoVoice.contextLines(question: .useful, usefulness: 7, daysSinceInstall: -3, isPaid: nil)
        XCTAssertEqual(lines, ["질문: useful", "설치: 0일"])
    }

    // MARK: - 보기

    func testChoiceTravelsAsUntranslatedID() {
        let choice = LeeoVoiceQuestion.notPaid.choices(roadmap: []).first { $0.id == "unaware" }
        let lines = LeeoVoice.contextLines(question: .notPaid, usefulness: nil, choice: choice,
                                           daysSinceInstall: 9, isPaid: false)
        XCTAssertEqual(lines, ["질문: notPaid", "고른 것: unaware", "설치: 9일", "유료: 아니오"])
    }

    /// 허브가 이 이름으로 센다 — 바꾸면 예전 답과 갈라진다.
    func testChoiceIDsStayTheSame() {
        XCTAssertEqual(LeeoVoiceQuestion.unmet.choices(roadmap: []).map(\.id),
                       ["missing", "hard", "slow", "price", "none"])
        XCTAssertEqual(LeeoVoiceQuestion.notPaid.choices(roadmap: []).map(\.id),
                       ["price", "free", "unaware", "thinking"])
        XCTAssertTrue(LeeoVoiceQuestion.useful.choices(roadmap: []).isEmpty)
    }

    func testWishOffersOnlyWhatIsNotOutYet() {
        let roadmap = [LeeoRoadmapItem(id: "out", status: .shipped("2026.40.1"), title: "나온 것"),
                       LeeoRoadmapItem(id: "now", status: .building, title: "만드는 것")]
            + (1...6).map { LeeoRoadmapItem(id: "p\($0)", status: .planned, title: "다음 \($0)") }
        XCTAssertEqual(LeeoVoiceQuestion.wish.choices(roadmap: roadmap).map(\.id), ["now", "p1", "p2", "p3", "p4"])
        XCTAssertTrue(LeeoVoiceQuestion.wish.choices(roadmap: []).isEmpty, "로드맵이 없으면 글로만 묻는다")
    }

    func testMessageJoinsChoiceAndText() {
        XCTAssertEqual(LeeoChoice.message("비싸요", text: "  "), "비싸요")
        XCTAssertEqual(LeeoChoice.message(nil, text: " 느려요 "), "느려요")
        XCTAssertEqual(LeeoChoice.message("비싸요", text: "월 구독이면 살게요"), "비싸요\n월 구독이면 살게요")
        XCTAssertEqual(LeeoChoice.message(nil, text: " "), "")
    }
}
