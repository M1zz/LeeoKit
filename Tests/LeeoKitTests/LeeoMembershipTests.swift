//
//  LeeoMembershipTests.swift
//  LeeoKitTests
//
//  회원 카드 등급: 요금제와 응원 중 높은 쪽. Plus 실버 · Pro 골드 · Max 플래티넘, Pro 에 커피 30잔이면 플래티넘.
//

import SwiftUI
import XCTest
@testable import LeeoKit

private enum PlanRowSpec: LeeoAppSpec {
    static let appName = "ClipKeyboard"
    static let developerEmail = "leeo@kakao.com"
    static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.Ysoup.Clip")
    static let legal = LeeoLegalConfig(privacyURL: URL(string: "https://example.com/privacy")!, supportURL: URL(string: "https://example.com/support")!)
    static let monetization = LeeoMonetization.free
    static let appStoreID: String? = "1543660502"
}

#if !os(watchOS)
/// 앱이 쓰는 모양 그대로 — Spec 하나만 적는다. 3.97.0 은 타입 인자가 둘이라 앱에서 컴파일되지 않았다.
private struct PlanRowAsAppsWriteIt: View {
    var body: some View {
        Section {
            LeeoPlanLink<PlanRowSpec> {
                LabeledContent("지금 쓰는 요금제", value: "Pro")
            }
            LeeoPlanLink<PlanRowSpec> {
                HStack { Text("지금 쓰는 요금제"); Spacer(); Text("Pro") }
                    .accessibilityElement(children: .combine)
            }
            LeeoMemberCardRow<PlanRowSpec>()
            // 앱이 아는 요금제를 넘기는 모양 (v3.99). 무료(nil)면 줄이 그대로다.
            LeeoPlanLink<PlanRowSpec>(LeeoPlan(id: "pro", name: "Pro", features: [.init(icon: "star", title: "위젯")])) {
                LabeledContent("지금 쓰는 요금제", value: "Pro")
            } plans: { Text("요금제") }
            LeeoPlanLink<PlanRowSpec>(nil) { Text("무료") } plans: { Text("요금제") }
            LeeoMemberCardRow<PlanRowSpec>(nil) { Text("요금제") }
        }
    }
}
#endif

@MainActor
final class LeeoMembershipTests: XCTestCase {

    func testGradeFromPlanOnly() {
        XCTAssertNil(LeeoCardGrade.of(planID: nil, supporter: nil))
        XCTAssertEqual(LeeoCardGrade.of(planID: "plus", supporter: nil), .silver)
        XCTAssertEqual(LeeoCardGrade.of(planID: "pro", supporter: nil), .gold)
        XCTAssertEqual(LeeoCardGrade.of(planID: "premium", supporter: nil), .gold)
        XCTAssertEqual(LeeoCardGrade.of(planID: "max", supporter: nil), .platinum)
    }

    func testGradeFromSupportOnly() {
        XCTAssertEqual(LeeoCardGrade.of(planID: nil, supporter: .supporter), .bronze)
        XCTAssertEqual(LeeoCardGrade.of(planID: nil, supporter: .regular), .bronze)
        XCTAssertEqual(LeeoCardGrade.of(planID: nil, supporter: .patron), .silver)
        XCTAssertEqual(LeeoCardGrade.of(planID: nil, supporter: .companion), .gold)
        XCTAssertEqual(LeeoCardGrade.of(planID: nil, supporter: .honorary), .platinum)
    }

    func testHigherOfTheTwo() {
        XCTAssertEqual(LeeoCardGrade.of(planID: "plus", supporter: .supporter), .silver)
        XCTAssertEqual(LeeoCardGrade.of(planID: "plus", supporter: .companion), .gold)
        XCTAssertEqual(LeeoCardGrade.of(planID: "pro", supporter: .patron), .gold)
        XCTAssertEqual(LeeoCardGrade.of(planID: "pro", supporter: .companion), .platinum)
    }

    func testMembershipRemembersAndClearsPlan() {
        let defaults = UserDefaults(suiteName: "LeeoMembershipTests")!
        defaults.removePersistentDomain(forName: "LeeoMembershipTests")
        let m = LeeoMembership(defaults: defaults)
        XCTAssertNil(m.grade)
        m.notePlan(id: "plus", name: "Plus")
        m.noteSupporter(points: 3)
        XCTAssertEqual(LeeoMembership(defaults: defaults).grade, .silver, "다시 켜도 남는다")
        XCTAssertEqual(m.cardTitle, "Plus")
        m.notePlan(id: nil, name: nil)
        XCTAssertNil(m.grade, "구독이 끝나면 응원한 사람이어도 카드가 없다")
        XCTAssertEqual(m.cardTitle, LeeoMemberCardText.thanks)
    }

    /// 카드는 요금제를 구독하거나 산 사람에게만. 응원은 아무리 많아도 카드를 만들지 않고, 가진 카드만 올린다.
    func testCardNeedsAPlan() {
        let defaults = UserDefaults(suiteName: "LeeoMembershipTests.plan")!
        defaults.removePersistentDomain(forName: "LeeoMembershipTests.plan")
        let m = LeeoMembership(defaults: defaults)
        m.noteSupporter(points: 1000)
        XCTAssertNil(m.grade)
        m.notePlan(id: "plus", name: "Plus")
        XCTAssertEqual(m.grade, .platinum)
    }

    #if !os(watchOS)
    func testPlanRowBuildsWithOneTypeArgument() {
        _ = PlanRowAsAppsWriteIt().body
    }
    #endif

    func testTierFromProductIDs() {
        XCTAssertEqual(LeeoStore.tierFromProducts(["com.leeo.app.plus.monthly"]).id, "plus")
        XCTAssertEqual(LeeoStore.tierFromProducts(["com.leeo.app.plus.monthly", "com.leeo.app.pro.yearly"]).id, "pro")
        XCTAssertEqual(LeeoStore.tierFromProducts(["com.leeo.app.max_lifetime"]).id, "max")
        XCTAssertEqual(LeeoStore.tierFromProducts(["month"]).id, "pro")
        XCTAssertEqual(LeeoStore.tierFromProducts(["com.leeo.productive.plus.year"]).id, "plus", "낱말 단위로만 본다")
    }

    /// 권한을 열지 않는 곁 스토어(한땀 필터 팩)는 회원 카드의 요금제를 지우지 않는다.
    func testSideStoreWithoutEntitlementsDoesNotTouchMembership() {
        let packs = LeeoPaywallConfig(productIDs: ["com.app.pack.retro"], entitlementIDs: [])
        XCTAssertFalse(LeeoStore.speaksForMembership(packs))
        let plan = LeeoPaywallConfig(productIDs: ["com.app.pro.yearly"])
        XCTAssertTrue(LeeoStore.speaksForMembership(plan))
    }

    /// Pro 권한 없이 Plus 상품만 가진 사람도 회원 카드에 Plus 등급이 선다(권한은 열지 않는다).
    func testPlusOnlyBuyerGetsPlusTier() {
        let plus = LeeoTier(id: "plus", name: "Plus", productIDs: ["app.plus.lifetime"], features: [])
        let pro = LeeoTier(id: "pro", name: "Pro", productIDs: ["app.pro.yearly"], features: [])
        let gate = LeeoGatePolicy(freeLimits: [:], proOnly: [], tiers: [plus, pro])
        XCTAssertEqual(LeeoStore.lowerTierIndex(gate, owned: ["app.plus.lifetime"], hasPro: false), 0)
        XCTAssertNil(LeeoStore.lowerTierIndex(gate, owned: [], hasPro: false))
        XCTAssertNil(LeeoStore.lowerTierIndex(gate, owned: ["app.plus.lifetime"], hasPro: true))
        XCTAssertEqual(LeeoCardGrade.of(planID: "plus", supporter: nil), .silver)
    }
}
