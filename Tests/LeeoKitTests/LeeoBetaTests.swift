import XCTest
@testable import LeeoKit

final class LeeoBetaTests: XCTestCase {
    private let config = LeeoBetaConfig(testFlightURL: URL(string: "https://testflight.apple.com/join/ABCDEFGH")!)

    func testNoLinkNoInvite() {
        XCTAssertFalse(LeeoBeta.invites(config: nil, isBetaBuild: false, dismissed: false,
                                        hasSentFeedback: true, launchCount: 100))
    }

    func testBetaBuildShowsTesterNotInvite() {
        XCTAssertFalse(LeeoBeta.invites(config: config, isBetaBuild: true, dismissed: false,
                                        hasSentFeedback: true, launchCount: 100))
    }

    func testDismissedStaysHidden() {
        XCTAssertFalse(LeeoBeta.invites(config: config, isBetaBuild: false, dismissed: true,
                                        hasSentFeedback: true, launchCount: 100))
    }

    /// 아무에게나 띄우지 않는다 — 의견을 보냈거나 자주 연 사람에게만.
    func testOnlyEngagedPeopleAreInvited() {
        XCTAssertFalse(LeeoBeta.invites(config: config, isBetaBuild: false, dismissed: false,
                                        hasSentFeedback: false, launchCount: 9))
        XCTAssertTrue(LeeoBeta.invites(config: config, isBetaBuild: false, dismissed: false,
                                       hasSentFeedback: false, launchCount: 10))
        XCTAssertTrue(LeeoBeta.invites(config: config, isBetaBuild: false, dismissed: false,
                                       hasSentFeedback: true, launchCount: 1))
    }

    /// 첫 문장은 가장 깊이 함께한 쪽으로 — 채택 > 의견 > 자주 연 사람.
    func testAudiencePrefersDeepestEngagement() {
        func pick(adopted: Bool, sent: Bool, launches: Int, recruiting: Bool = true) -> LeeoBetaAudience? {
            LeeoBeta.audience(config: config, isBetaBuild: false, dismissed: false, recruiting: recruiting,
                              hasAdoptedFeedback: adopted, hasSentFeedback: sent, launchCount: launches)
        }
        XCTAssertEqual(pick(adopted: true, sent: true, launches: 50), .adopted)
        XCTAssertEqual(pick(adopted: false, sent: true, launches: 50), .sentFeedback)
        XCTAssertEqual(pick(adopted: false, sent: false, launches: 10), .frequent)
        XCTAssertNil(pick(adopted: false, sent: false, launches: 9))
    }

    /// 모집을 멈추면(원격 betaRecruiting = 0) 채택된 사람에게도 묻지 않는다.
    func testStoppedRecruitingInvitesNobody() {
        XCTAssertNil(LeeoBeta.audience(config: config, isBetaBuild: false, dismissed: false, recruiting: false,
                                       hasAdoptedFeedback: true, hasSentFeedback: true, launchCount: 100))
    }

    /// 이야기 페이지는 앱의 언어로 연다.
    func testStoryURLCarriesLanguage() {
        XCTAssertEqual(LeeoBeta.storyURL(config, language: "ja").absoluteString,
                       "https://m1zz.github.io/portfolio-github-pages/beta/?lang=ja")
        XCTAssertEqual(LeeoBeta.storyURL(config, language: nil), config.rulesURL)
    }

    /// "이번 업데이트에서 특히" 는 적은 버전에서만 — 지난 과제가 다음 빌드에 남지 않게.
    func testFocusOnlyForItsVersion() {
        let withFocus = LeeoBetaConfig(testFlightURL: config.testFlightURL, everyday: ["a"],
                                       focus: LeeoBetaFocus(version: "2026.52.1", items: ["새 선물"]))
        XCTAssertEqual(LeeoBeta.currentFocus(withFocus, appVersion: "2026.52.1"), ["새 선물"])
        XCTAssertNil(LeeoBeta.currentFocus(withFocus, appVersion: "2026.52.2"))
        XCTAssertNil(LeeoBeta.currentFocus(config, appVersion: "2026.52.1"))
        XCTAssertNil(LeeoBeta.currentFocus(LeeoBetaConfig(testFlightURL: config.testFlightURL,
                                                          focus: LeeoBetaFocus(version: "1", items: [])), appVersion: "1"))
    }

    /// 허브가 이 이름으로 지원한 사람을 센다 — 바꾸면 숫자가 끊긴다. 지원은 한 번 누르면 한 번.
    func testJoinIsRecordedForHub() {
        var names: [String] = []
        let before = LeeoBeta.registration
        defer { LeeoBeta.registration = before }
        LeeoBeta.registration = .init(config: config, sentFeedback: { [] }, refreshRecruiting: { true },
                                      log: { names.append($0) })
        LeeoBeta.trackShown()
        LeeoBeta.trackJoin()
        XCTAssertEqual(names, ["beta_invite_shown", "beta_join"])
    }

    func testOnlySandboxIsBeta() {
        XCTAssertTrue(LeeoBeta.isSandbox("Sandbox"))
        XCTAssertFalse(LeeoBeta.isSandbox("Production"))
        XCTAssertFalse(LeeoBeta.isSandbox("Xcode"))
    }

    func testRulesPageDefault() {
        XCTAssertEqual(config.rulesURL.absoluteString, "https://m1zz.github.io/portfolio-github-pages/beta/")
        XCTAssertEqual(LeeoBeta.graduationCycles, 6)
    }

    func test설정_줄은_모집_중이면_누구에게나() {
        XCTAssertTrue(LeeoBeta.showsRow(config: config, isBetaBuild: false, recruiting: true))
        XCTAssertFalse(LeeoBeta.showsRow(config: nil, isBetaBuild: false, recruiting: true))
        XCTAssertFalse(LeeoBeta.showsRow(config: config, isBetaBuild: true, recruiting: true))
        XCTAssertFalse(LeeoBeta.showsRow(config: config, isBetaBuild: false, recruiting: false))
    }
}
