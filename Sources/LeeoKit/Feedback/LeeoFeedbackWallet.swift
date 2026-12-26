//
//  LeeoFeedbackWallet.swift
//  LeeoKit
//
//  채택된 의견은 그 앱 안의 **화폐**다 — 채택 하나가 1개, 모아서 Plus · Pro 로 바꾼다.
//
//  어떻게 (서버 없이 공용 DB 로):
//   - 개발자가 FeedbackHub 에서 의견을 채택하면, 허브가 보낸 사람의 지갑 레코드
//     `feedbackwallet-<번들>-<사용자>` 에 번 것(`earned`) · 살 수 있는 것(`items`, "등급|값|묶음 열쇠") 을 적는다.
//     값은 허브가 정한다 — 앱 업데이트 없이 바꿀 수 있다.
//   - 바꿀 때 앱은 자기 이름으로 쓴 기록 `feedbackspend-<번들>-<사용자>-<n>`(1번부터 빈 번호)을 먼저 남기고,
//     허브가 채워 둔 선물 코드 묶음(`LeeoOfferCodePool`)에서 한 장을 꺼내 그 기록에 적는다.
//     묶음이 비었으면 쓴 기록을 지운다(돌려준다).
//   - 남은 것 = 번 것 − 쓴 기록의 값 합. 기록은 iCloud 에 있으니 기기를 바꿔도 같다.
//   - 모두 이름으로 집어 읽는다 — 쿼리 인덱스가 필요 없고, 남의 지갑을 훑을 길도 없다.
//
//  ⚠️ 지갑은 **개발자가 만든 것**만 믿는다(자기가 만든 지갑은 버린다). 쓴 기록은 **자기가 만든 것**만 센다.
//  ⚠️ 타입이 아직 Production 에 없으면 읽기가 실패한다. 그때는 조용히 지갑이 없는 것으로 본다.
//

import Foundation
import CloudKit

// MARK: - 모양 (순수 규칙 - 시험이 여기를 본다)

/// 채택으로 바꿀 수 있는 것 하나. 등급 이름("Plus", "Pro")은 고유명사라 번역하지 않는다.
public struct LeeoFeedbackShopItem: Codable, Hashable, Sendable, Identifiable {
    public let tier: String
    /// 값 — 채택 몇 개.
    public let cost: Int
    /// 코드를 꺼낼 묶음의 열쇠(`LeeoOfferCode.bundleId`).
    let poolKey: String

    public var id: String { tier }

    /// 지갑 레코드의 `items` 한 줄 "등급|값|묶음 열쇠". 모양이 틀리면 nil.
    static func parse(_ line: String) -> LeeoFeedbackShopItem? {
        let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, !parts[0].isEmpty, let cost = Int(parts[1]), cost > 0, !parts[2].isEmpty else { return nil }
        return LeeoFeedbackShopItem(tier: parts[0], cost: cost, poolKey: parts[2])
    }
}

/// 바꾼 한 번.
public struct LeeoFeedbackSpend: Codable, Hashable, Sendable, Identifiable {
    /// 쓴 기록의 번호(1부터).
    public let index: Int
    public let tier: String
    public let cost: Int
    let poolKey: String
    let appStoreID: String?
    /// 꺼낸 오퍼 코드. 꺼내다 멈췄으면 nil — 다시 누르면 같은 코드가 나온다.
    public var code: String?
    public let date: Date

    public var id: Int { index }

    /// App Store 의 코드 사용 링크. 코드를 꺼내기 전엔 nil.
    public var redeemURL: URL? { code.flatMap { LeeoOfferCodePool.redeemURL(code: $0, appStoreID: appStoreID) } }
}

/// 이 앱에서 내 채택 지갑.
public struct LeeoFeedbackWallet: Codable, Hashable, Sendable {
    /// 지금까지 채택된 의견 수(번 것).
    public var earned: Int
    public var items: [LeeoFeedbackShopItem]
    var appStoreID: String?
    /// 바꾼 기록, 오래된 것부터.
    public var spends: [LeeoFeedbackSpend]

    public var spent: Int { spends.reduce(0) { $0 + $1.cost } }
    /// 남은 것 = 번 것 − 쓴 것.
    public var balance: Int { max(0, earned - spent) }

    public func canBuy(_ item: LeeoFeedbackShopItem) -> Bool { balance >= item.cost }
    /// 이것까지 더 모아야 할 개수.
    public func missing(for item: LeeoFeedbackShopItem) -> Int { max(0, item.cost - balance) }
    /// 진행 막대 값(0~1) — 가장 싼 것까지.
    public func fraction(toward item: LeeoFeedbackShopItem) -> Double {
        item.cost > 0 ? min(1, Double(balance) / Double(item.cost)) : 0
    }

    /// 다음 쓴 기록 번호 — 이미 있는 번호(남이 먼저 만든 것 포함)를 피한 가장 작은 수.
    static func nextIndex(taken: Set<Int>) -> Int {
        var index = 1
        while taken.contains(index) { index += 1 }
        return index
    }
}

/// 아직 지갑이 없을 때 안내에 쓰는 값. 허브 `FeedbackRewards.prices` 와 같게 둔다.
public enum LeeoFeedbackRewards {
    /// 보상은 평생이 아니라 1개월 — 월 구독에 건 "1개월 무료" 오퍼 코드다. 허브가 등급 이름 끝에 `·1m` 를 붙여 보낸다.
    public static let firstTier = "Plus·1m"
    public static let firstCost = 5
    public static let secondTier = "Pro·1m"
    public static let secondCost = 10

    /// 1개월 보상 등급의 끝 표시. 허브(`GiftCodePool.rewardSuffix`)와의 계약 — 바꾸지 않는다.
    public static let rewardSuffix = "·1m"

    /// 아직 채택이 없는 사람에게 보여 줄 목표 — **이 앱이 파는 월 구독에 있는 등급만.**
    /// 보상은 월 구독에 건 코드라서, 월 구독이 없는 앱에서 약속하면 거짓말이 된다. 상품 이름에 등급이 안 적혀 있어도 넣지 않는다.
    static func expectedItems(productIDs: [String]) -> [LeeoFeedbackShopItem] {
        let monthly = productIDs.map { $0.lowercased() }.filter { $0.contains("month") }
        return [(firstTier, firstCost, "plus"), (secondTier, secondCost, "pro")].compactMap { tier, cost, word in
            monthly.contains { $0.split(whereSeparator: { !$0.isLetter }).contains { $0 == word } }
                ? LeeoFeedbackShopItem(tier: tier, cost: cost, poolKey: "") : nil
        }
    }

    public static func isReward(_ tier: String) -> Bool { tier.hasSuffix(rewardSuffix) }

    /// 화면에 보이는 등급 이름 — "Pro·1m" → "Pro 1개월" · "Pro (1 month)". 표시가 없으면 그대로.
    public static func displayName(_ tier: String) -> String {
        guard isReward(tier) else { return tier }
        return String(format: L("%@ 1개월", comment: "Feedback reward tier that lasts one month, e.g. 'Pro 1개월' / 'Pro (1 month)'. %@ is Plus or Pro"),
                      String(tier.dropLast(rewardSuffix.count)))
    }

    /// 보상이 끝난 뒤를 숨기지 않는다 — 무료 체험 오퍼라 해지하지 않으면 월 구독으로 이어진다.
    public static var renewalNote: String {
        L("1개월 동안 무료예요. 그 뒤에는 해지하지 않으면 월 구독으로 이어지고, App Store 구독 설정에서 언제든 해지할 수 있어요.",
          comment: "Feedback reward: one-month free subscription renews monthly unless cancelled")
    }
}

// MARK: - 서비스

extension LeeoFeedbackService {

    static let walletRecordType = "LeeoFeedbackWallet"
    static let spendRecordType = "LeeoFeedbackSpend"

    /// 허브가 지갑을 찾는 열쇠 — 피드백 레코드의 `appId` 와 같은 값.
    private var walletBundleID: String { config.appIdentifier ?? Bundle.main.bundleIdentifier ?? "-" }

    private var walletKey: String { "leeo.feedback.wallet.\(config.containerIdentifier).\(walletBundleID)" }

    /// 마지막으로 읽은 지갑(이 기기). 서버를 읽지 않는다 — 화면을 바로 그릴 때.
    public var cachedWallet: LeeoFeedbackWallet? {
        guard let data = UserDefaults.standard.data(forKey: walletKey) else { return nil }
        return try? JSONDecoder().decode(LeeoFeedbackWallet.self, from: data)
    }

    private func cache(_ wallet: LeeoFeedbackWallet?) {
        if let wallet, let data = try? JSONEncoder().encode(wallet) {
            UserDefaults.standard.set(data, forKey: walletKey)
        } else {
            UserDefaults.standard.removeObject(forKey: walletKey)
        }
    }

    private static func walletName(_ bundle: String, _ user: String) -> String { "feedbackwallet-\(bundle)-\(user)" }
    private static func spendName(_ bundle: String, _ user: String, _ index: Int) -> String {
        "feedbackspend-\(bundle)-\(user)-\(index)"
    }

    private static func isMine(_ record: CKRecord, user: String) -> Bool {
        guard let creator = record.creatorUserRecordID?.recordName else { return false }
        return creator == user || creator == CKCurrentUserDefaultName
    }

    /// 지갑을 서버에서 읽는다. 채택된 적이 없으면 nil.
    ///
    /// ⚠️ 던지지 않는다. iCloud 가 꺼져 있거나 타입이 배포 전이면 이 기기에 남은 값을 돌려준다.
    @discardableResult
    public func refreshWallet() async -> LeeoFeedbackWallet? {
        (try? await loadWallet())?.wallet ?? cachedWallet
    }

    /// 지갑과, 이미 쓰인 기록 번호(남이 만든 것 포함).
    private func loadWallet() async throws -> (wallet: LeeoFeedbackWallet?, taken: Set<Int>, user: String) {
        let container = CKContainer(identifier: config.containerIdentifier)
        let db = container.publicCloudDatabase
        let user = try await container.userRecordID().recordName
        let bundle = walletBundleID

        let walletRecord: CKRecord
        do {
            walletRecord = try await db.record(for: CKRecord.ID(recordName: Self.walletName(bundle, user)))
        } catch let error as CKError where error.code == .unknownItem {
            cache(nil)
            return (nil, [], user)
        }
        // 자기가 만든 지갑은 믿지 않는다 — 번 것은 허브(개발자)만 적는다.
        guard !Self.isMine(walletRecord, user: user) else {
            cache(nil)
            return (nil, [], user)
        }

        var spends: [LeeoFeedbackSpend] = []
        var taken = Set<Int>()
        var start = 1
        while start < 500 {
            let ids = (start..<start + 20).map { CKRecord.ID(recordName: Self.spendName(bundle, user, $0)) }
            let results = try await db.records(for: ids)
            var foundAny = false
            for (offset, id) in ids.enumerated() {
                guard case .success(let record)? = results[id] else { continue }
                foundAny = true
                let index = start + offset
                taken.insert(index)
                guard Self.isMine(record, user: user),
                      let tier = record["tier"] as? String,
                      let cost = (record["cost"] as? NSNumber)?.intValue,
                      let pool = record["poolKey"] as? String else { continue }
                spends.append(LeeoFeedbackSpend(index: index, tier: tier, cost: cost, poolKey: pool,
                                                appStoreID: record["appStoreID"] as? String,
                                                code: (record["code"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                                                date: record.creationDate ?? Date()))
            }
            if !foundAny { break }
            start += 20
        }

        let wallet = LeeoFeedbackWallet(
            earned: (walletRecord["earned"] as? NSNumber)?.intValue ?? 0,
            items: ((walletRecord["items"] as? [String]) ?? []).compactMap(LeeoFeedbackShopItem.parse)
                .sorted { $0.cost < $1.cost },
            appStoreID: walletRecord["appStoreID"] as? String,
            spends: spends)
        cache(wallet)
        return (wallet, taken, user)
    }

    /// 채택을 써서 바꾼다 — 쓴 기록을 남기고 묶음에서 코드를 꺼낸다. 코드가 든 기록을 돌려준다.
    public func buy(_ item: LeeoFeedbackShopItem) async throws -> LeeoFeedbackSpend {
        let loaded: (wallet: LeeoFeedbackWallet?, taken: Set<Int>, user: String)
        do { loaded = try await loadWallet() } catch { throw LeeoGiftError.network }
        guard let wallet = loaded.wallet, let current = wallet.items.first(where: { $0.tier == item.tier }) else {
            throw LeeoGiftError.notFound
        }
        guard wallet.canBuy(current) else { throw LeeoGiftError.invalidGift }

        let container = CKContainer(identifier: config.containerIdentifier)
        let db = container.publicCloudDatabase
        let bundle = walletBundleID
        let user = loaded.user

        // 쓴 기록을 먼저 — 다른 기기가 같은 번호를 막 썼으면 다음 번호로 한 번 더.
        var taken = loaded.taken
        var saved: CKRecord?
        for _ in 0..<3 {
            let index = LeeoFeedbackWallet.nextIndex(taken: taken)
            let record = CKRecord(recordType: Self.spendRecordType,
                                  recordID: CKRecord.ID(recordName: Self.spendName(bundle, user, index)))
            record["tier"] = current.tier
            record["cost"] = current.cost as NSNumber
            record["poolKey"] = current.poolKey
            if let appStoreID = wallet.appStoreID { record["appStoreID"] = appStoreID }
            do {
                saved = try await db.save(record)
                break
            } catch let error as CKError where error.code == .serverRecordChanged || error.code == .permissionFailure {
                taken.insert(index)
            }
        }
        guard let record = saved, let index = Int(record.recordID.recordName.split(separator: "-").last ?? "") else {
            throw LeeoGiftError.network
        }

        let code: String
        do {
            code = try await claimCode(poolKey: current.poolKey, user: user, index: index)
        } catch {
            // 코드를 못 꺼냈으면 쓴 것을 돌려준다.
            _ = try? await db.deleteRecord(withID: record.recordID)
            throw error
        }
        record["code"] = code
        _ = try? await db.save(record)

        let spend = LeeoFeedbackSpend(index: index, tier: current.tier, cost: current.cost, poolKey: current.poolKey,
                                      appStoreID: wallet.appStoreID, code: code, date: record.creationDate ?? Date())
        var next = wallet
        next.spends.append(spend)
        cache(next)
        return spend
    }

    /// 꺼내다 멈춘 기록의 코드를 다시 꺼낸다. 같은 기록이면 어느 기기에서든 같은 코드다.
    public func code(for spend: LeeoFeedbackSpend) async throws -> LeeoFeedbackSpend {
        if spend.code != nil { return spend }
        let user: String
        do { user = try await CKContainer(identifier: config.containerIdentifier).userRecordID().recordName }
        catch { throw LeeoGiftError.iCloudUnavailable }
        var next = spend
        let code = try await claimCode(poolKey: spend.poolKey, user: user, index: spend.index)
        next.code = code
        // 기록에도 적어 둔다 — 다른 기기에서 바로 보이게.
        let db = CKContainer(identifier: config.containerIdentifier).publicCloudDatabase
        let id = CKRecord.ID(recordName: Self.spendName(walletBundleID, user, spend.index))
        if let record = try? await db.record(for: id) {
            record["code"] = code
            _ = try? await db.save(record)
        }
        await refreshWallet()
        return next
    }

    private func claimCode(poolKey: String, user: String, index: Int) async throws -> String {
        let db = CKContainer(identifier: config.containerIdentifier).publicCloudDatabase
        let owner = "feedbackspend-\(user)-\(index)"
        return try await LeeoOfferCodePool.claim(in: db, poolKey: poolKey,
                                                 bundleID: Bundle.main.bundleIdentifier ?? "-",
                                                 owner: owner, issueName: "offerissue-\(poolKey)-\(owner)")
    }
}
