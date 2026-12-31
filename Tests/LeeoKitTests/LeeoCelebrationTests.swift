//
//  LeeoCelebrationTests.swift
//  LeeoKitTests
//
//  축하 · 감사: 돈을 낸 순간(유료 결제 · 팁)에만 한 번. 무료 사용자 · 이미 유료인 사람에게는 띄우지 않는다.
//

import XCTest
@testable import LeeoKit

@MainActor
final class LeeoCelebrationTests: XCTestCase {

    func test_방금_유료가_되면_축하한다_한_실행에_한_번() {
        let c = LeeoCelebration()
        c.noteOwned(tierID: "pro", tierName: "Pro", justNow: true)
        XCTAssertEqual(c.current, .upgraded(tier: "Pro"))
        c.dismiss()
        // 앱의 다른 스토어가 같은 결제를 또 알려도 다시 띄우지 않는다
        c.noteOwned(tierID: "pro", tierName: "Pro", justNow: true)
        XCTAssertNil(c.current)
    }

    func test_이미_유료면_아무것도_띄우지_않는다() {
        let c = LeeoCelebration()
        c.noteOwned(tierID: "plus", tierName: "Plus", justNow: false)
        XCTAssertNil(c.current)
        // Pro 로 오르면 그건 새로 낸 것이다
        c.noteOwned(tierID: "pro", tierName: "Pro", justNow: true)
        XCTAssertEqual(c.current, .upgraded(tier: "Pro"))
    }

    func test_등급이_오르면_앞뒤_등급을_함께_알린다() {
        let card = LeeoMembership.shared
        defer { card.notePlan(id: nil, name: nil) }
        card.notePlan(id: nil, name: nil)
        let c = LeeoCelebration()
        // 처음 유료가 된 것은 오른 것이 아니다
        c.noteOwned(tierID: "plus", tierName: "Plus", justNow: true)
        XCTAssertNil(c.rise)
        c.noteOwned(tierID: "pro", tierName: "Pro", justNow: true)
        XCTAssertEqual(c.current, .upgraded(tier: "Pro"))
        XCTAssertEqual(c.rise, LeeoGradeRise(from: .silver, fromTier: "Plus", to: .gold))
        // 뒤이어 팁을 보내면 지난 등급 이야기는 따라오지 않는다
        c.dismiss()
        c.noteDonation()
        XCTAssertNil(c.rise)
    }

    func test_팁을_보내면_고마움을_한_번() {
        let c = LeeoCelebration()
        c.noteDonation()
        XCTAssertEqual(c.current, .donated)
    }

    func test_결제_축하가_팁보다_앞선다() {
        let c = LeeoCelebration()
        c.noteOwned(tierID: "pro", tierName: "Pro", justNow: true)
        c.noteDonation()
        XCTAssertEqual(c.current, .upgraded(tier: "Pro"))
    }

    func test_문구에_등급_이름이_들어간다() {
        XCTAssertTrue(LeeoCelebrationMoment.upgraded(tier: "Pro").lines[0].contains("Pro"))
        XCTAssertFalse(LeeoCelebrationMoment.donated.lines.isEmpty)
    }

    func test_콘페티_색_묶음은_여럿이다() {
        XCTAssertGreaterThanOrEqual(LeeoConfetti.palettes(accent: .blue).count, 4)
    }

    func test_콘페티는_두세_번_나눠_터지고_모양이_섞인다() {
        for _ in 0..<20 {
            let particles = LeeoConfetti.bursts(accent: .blue)
            let pops = Set(particles.map { "\($0.origin.x),\($0.origin.y)" })
            XCTAssertTrue((2...3).contains(pops.count))
            XCTAssertGreaterThanOrEqual(Set(particles.map { "\($0.piece)" }).count, 3)
            XCTAssertTrue(particles.allSatisfy { $0.vy < 0.4 }, "위쪽으로 터진다")
        }
    }

    func test_동작_줄이기면_날아다니지_않는다() {
        XCTAssertTrue(LeeoConfetti.twinkles(accent: .blue).allSatisfy { $0.vx == 0 && $0.vy == 0 })
    }
}
