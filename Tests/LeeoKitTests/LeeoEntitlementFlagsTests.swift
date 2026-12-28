import XCTest
@testable import LeeoKit

final class LeeoEntitlementFlagsTests: XCTestCase {
    private typealias Flags = LeeoEntitlementFlags

    func test_가진_것이_없으면_셋_다_꺼진다() {
        XCTAssertEqual(Flags.metrics(holdings: []), ["flag.isPaid": 0, "flag.isTrial": 0, "flag.isComped": 0])
    }

    func test_산_것이_하나라도_있으면_결제이고_나머지는_꺼진다() {
        let flags = Flags.metrics(holdings: [.trial, .comped, .bought], openWithoutBuying: true)
        XCTAssertEqual(flags, ["flag.isPaid": 1, "flag.isTrial": 0, "flag.isComped": 0])
    }

    func test_체험만_있으면_결제가_아니다() {
        XCTAssertEqual(Flags.metrics(holdings: [.trial]), ["flag.isPaid": 0, "flag.isTrial": 1, "flag.isComped": 0])
    }

    func test_돈_없이_열렸으면_무상이다() {
        XCTAssertEqual(Flags.metrics(holdings: [.comped])["flag.isComped"], 1)
        XCTAssertEqual(Flags.metrics(holdings: [], openWithoutBuying: true),
                       ["flag.isPaid": 0, "flag.isTrial": 0, "flag.isComped": 1])
    }

    func test_결제_한_건을_읽는다() {
        XCTAssertEqual(Flags.holding(familyShared: false, isFree: false, isIntroductory: false), .bought)
        // 첫 달 할인처럼 돈을 낸 혜택은 결제다.
        XCTAssertEqual(Flags.holding(familyShared: false, isFree: false, isIntroductory: true), .bought)
        XCTAssertEqual(Flags.holding(familyShared: false, isFree: true, isIntroductory: true), .trial)
        // 무료 코드(선물 · 보상)는 돈을 내지 않았다.
        XCTAssertEqual(Flags.holding(familyShared: false, isFree: true, isIntroductory: false), .comped)
        XCTAssertEqual(Flags.holding(familyShared: true, isFree: false, isIntroductory: false), .comped)
    }

    func test_읽기_전에는_아무것도_싣지_않고_바뀔_때만_알린다() {
        let name = "flags." + UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertTrue(Flags.current(defaults).isEmpty)
        let free = Flags.metrics(holdings: [])
        XCTAssertTrue(Flags.note(free, defaults: defaults))
        XCTAssertFalse(Flags.note(free, defaults: defaults))
        XCTAssertTrue(Flags.note(Flags.metrics(holdings: [.bought]), defaults: defaults))
        XCTAssertEqual(Flags.current(defaults)["flag.isPaid"], 1)
    }
}
