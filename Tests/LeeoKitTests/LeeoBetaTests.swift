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

    func testOnlySandboxIsBeta() {
        XCTAssertTrue(LeeoBeta.isSandbox("Sandbox"))
        XCTAssertFalse(LeeoBeta.isSandbox("Production"))
        XCTAssertFalse(LeeoBeta.isSandbox("Xcode"))
    }

    func testRulesPageDefault() {
        XCTAssertEqual(config.rulesURL.absoluteString, "https://m1zz.github.io/portfolio-github-pages/beta/")
        XCTAssertEqual(LeeoBeta.graduationCycles, 6)
    }
}
