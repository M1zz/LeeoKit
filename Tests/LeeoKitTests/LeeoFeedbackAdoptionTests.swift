import XCTest
@testable import LeeoKit

final class LeeoFeedbackAdoptionTests: XCTestCase {

    private func item(_ id: String) -> LeeoSentFeedback {
        LeeoSentFeedback(id: id, type: "suggestion", excerpt: id, sentAt: Date())
    }

    private func spend(_ index: Int, cost: Int) -> LeeoFeedbackSpend {
        LeeoFeedbackSpend(index: index, tier: cost == 5 ? "Plus" : "Pro", cost: cost, poolKey: "app",
                          appStoreID: nil, code: nil, date: Date())
    }

    func testAdoptionIsMergedAndMarksUnread() {
        let list = [item("a"), item("b")]
        let merged = LeeoFeedbackLedger.merging(
            replies: ["a": ("고마워요", Date())],
            adoptions: ["a": LeeoFeedbackAdoption(count: 3)],
            into: list)
        XCTAssertEqual(merged[0].adoption?.count, 3)
        XCTAssertFalse(merged[0].replySeen)
        XCTAssertNil(merged[1].adoption)
    }

    func testOldLedgerWithoutAdoptionStillDecodes() throws {
        let old = #"[{"id":"x","type":"bug","excerpt":"e","sentAt":0,"replySeen":true}]"#
        let list = try JSONDecoder().decode([LeeoSentFeedback].self, from: Data(old.utf8))
        XCTAssertNil(list.first?.adoption)
    }

    func testShopLineParsing() {
        let item = LeeoFeedbackShopItem.parse("Plus|5|com.app#com.app.plus")
        XCTAssertEqual(item?.tier, "Plus")
        XCTAssertEqual(item?.cost, 5)
        XCTAssertEqual(item?.poolKey, "com.app#com.app.plus")
        XCTAssertNil(LeeoFeedbackShopItem.parse("Plus|five|key"))
        XCTAssertNil(LeeoFeedbackShopItem.parse("Plus|0|key"))
        XCTAssertNil(LeeoFeedbackShopItem.parse("Plus|5"))
    }

    func testBalanceIsEarnedMinusSpent() {
        let plus = LeeoFeedbackShopItem(tier: "Plus", cost: 5, poolKey: "p")
        let pro = LeeoFeedbackShopItem(tier: "Pro", cost: 10, poolKey: "q")
        var wallet = LeeoFeedbackWallet(earned: 12, items: [plus, pro], appStoreID: nil, spends: [])
        XCTAssertEqual(wallet.balance, 12)
        XCTAssertTrue(wallet.canBuy(pro))

        wallet.spends = [spend(1, cost: 10)]
        XCTAssertEqual(wallet.balance, 2)
        XCTAssertFalse(wallet.canBuy(plus))
        XCTAssertEqual(wallet.missing(for: plus), 3)
        XCTAssertEqual(wallet.fraction(toward: plus), 0.4, accuracy: 0.0001)

        // 번 것보다 많이 쓴 기록이 있어도 음수가 되지 않는다.
        wallet.spends.append(spend(2, cost: 5))
        XCTAssertEqual(wallet.balance, 0)
    }

    func testNextIndexSkipsTakenNumbers() {
        XCTAssertEqual(LeeoFeedbackWallet.nextIndex(taken: []), 1)
        XCTAssertEqual(LeeoFeedbackWallet.nextIndex(taken: [1, 2, 4]), 3)
    }
}
