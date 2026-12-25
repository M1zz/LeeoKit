import XCTest
@testable import LeeoKit

final class LeeoPriceLadderTests: XCTestCase {
    /// 벅뚜벅뚜 Pro 에 가까운 값: 월 3,300 · 연 7,700 · 평생 17,000.
    func testTypicalLadder() {
        let ladder = LeeoPriceLadder(monthly: 3300, yearly: 7700, lifetime: 17000)
        XCTAssertEqual(ladder.yearOfMonthly, 39600)
        XCTAssertEqual(ladder.yearlySavingPercent, 80)   // 80.6% 를 내림 — 부풀리지 않는다
        XCTAssertEqual(ladder.yearlyAsMonths, 2.3)
        XCTAssertEqual(ladder.lifetimeAsYears, 2.2)
        XCTAssertEqual(ladder.lifetimeFreeFromYear, 3)
        XCTAssertFalse(ladder.isInverted)
    }

    func testExactlyTwoYearsIsFreeFromThirdYear() {
        let ladder = LeeoPriceLadder(yearly: 10000, lifetime: 20000)
        XCTAssertEqual(ladder.lifetimeAsYears, 2.0)
        XCTAssertEqual(ladder.lifetimeFreeFromYear, 3)
    }

    func testSmallSavingHasNoBadge() {
        let ladder = LeeoPriceLadder(monthly: 1000, yearly: 11600)
        XCTAssertNil(ladder.yearlySavingPercent)
        XCTAssertNil(ladder.yearlyAsMonths)
    }

    /// 돈꼬마트: 평생이 연보다 싸다. 이득 문구는 서지 않고 뒤집힘으로 잡힌다.
    func testLifetimeCheaperThanYearlyIsInverted() {
        let ladder = LeeoPriceLadder(monthly: 3300, yearly: 8800, lifetime: 4400)
        XCTAssertNil(ladder.lifetimeAsYears)
        XCTAssertNil(ladder.lifetimeFreeFromYear)
        XCTAssertTrue(ladder.isInverted)
    }

    /// 조물조물: 평생이 연의 12.9배. 이득으로 읽히지 않으니 문구를 세우지 않는다(뒤집힌 것은 아니다).
    func testFarLifetimeSaysNothing() {
        let ladder = LeeoPriceLadder(yearly: 7700, lifetime: 99000)
        XCTAssertNil(ladder.lifetimeAsYears)
        XCTAssertFalse(ladder.isInverted)
    }

    func testYearlyNotCheaperIsInverted() {
        XCTAssertTrue(LeeoPriceLadder(monthly: 1000, yearly: 12000).isInverted)
    }

    func testMissingRungs() {
        let ladder = LeeoPriceLadder(yearly: 7700)
        XCTAssertNil(ladder.yearlySavingPercent)
        XCTAssertNil(ladder.lifetimeAsYears)
        XCTAssertFalse(ladder.isInverted)
        XCTAssertNil(LeeoPriceLadder(monthly: 0, yearly: 7700).monthly)
    }
}

final class LeeoPriceLadderExactPercentTests: XCTestCase {
    /// 딱 떨어지는 할인율은 그대로 적힌다(Double 로 셈하면 19 · 9 · 44 로 내려갔다).
    func testExactPercentsAreNotRoundedBelow() {
        XCTAssertEqual(LeeoPriceLadder(monthly: 1000, yearly: 9600).yearlySavingPercent, 20)
        XCTAssertEqual(LeeoPriceLadder(monthly: 1000, yearly: 10800).yearlySavingPercent, 10)
        XCTAssertEqual(LeeoPriceLadder(monthly: 1000, yearly: 6600).yearlySavingPercent, 45)
    }

    func testNoSavingWhenYearlyIsNotCheaper() {
        XCTAssertNil(LeeoPriceLadder(monthly: 1000, yearly: 12000).yearlySavingPercent)
        XCTAssertNil(LeeoPriceLadder(monthly: 1000, yearly: 15000).yearlySavingPercent)
    }
}
