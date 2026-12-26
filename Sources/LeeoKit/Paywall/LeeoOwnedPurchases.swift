//
//  LeeoOwnedPurchases.swift
//  LeeoKit
//
//  지금 가진 상품을 읽는 한 곳. 권한을 읽는 코드는 모두 여기를 거친다.
//
//  애플의 `Transaction.currentEntitlements` 는 결제가 멀쩡히 남아 있는데도 통째로 비어 올 때가 있다
//  (Xcode 27.2 · macOS 27.0.1 의 시험 스토어에서 늘 그렇다). 그대로 믿으면 산 사람이 무료로 떨어진다.
//  그래서 목록이 비었을 때만 결제 기록(`Transaction.all`)과 구독 상태로 다시 확인한다.
//  목록에 하나라도 있으면 애플의 답을 그대로 쓴다.
//

#if canImport(StoreKit)
import Foundation
import StoreKit

enum LeeoOwnedPurchases {

    struct Snapshot {
        var results: [VerificationResult<Transaction>]
        /// 애플 목록이 비어 결제 기록에서 찾았다. 버그 제보에 적어 실제 스토어에서도 생기는지 안다.
        var fromHistory: Bool
    }

    static func current() async -> Snapshot {
        var listed: [VerificationResult<Transaction>] = []
        for await result in Transaction.currentEntitlements { listed.append(result) }
        guard listed.isEmpty else { return Snapshot(results: listed, fromHistory: false) }

        // 상품마다 가장 최근의 살아 있는 결제 하나.
        var found: [String: VerificationResult<Transaction>] = [:]
        for await result in Transaction.all {
            guard case .verified(let t) = result, await isLive(t) else { continue }
            if let known = found[t.productID], known.unsafePayloadValue.purchaseDate >= t.purchaseDate { continue }
            found[t.productID] = result
        }
        return Snapshot(results: Array(found.values), fromHistory: !found.isEmpty)
    }

    private static func isLive(_ t: Transaction) async -> Bool {
        // 구독 상태는 구독에만, 그리고 회수되지 않은 결제에만 묻는다.
        var state: Product.SubscriptionInfo.RenewalState?
        if t.productType == .autoRenewable, t.revocationDate == nil, !t.isUpgraded, let group = t.subscriptionGroupID,
           let statuses = try? await Product.SubscriptionInfo.status(for: group), !statuses.isEmpty {
            // 그룹에 답은 있는데 이 상품이 없으면 다른 단계로 옮긴 것이다.
            state = statuses.first {
                if case .verified(let now) = $0.transaction { return now.productID == t.productID }
                return false
            }?.state ?? .expired
        }
        return isLive(type: t.productType, revoked: t.revocationDate != nil, upgraded: t.isUpgraded,
                      expires: t.expirationDate, state: state)
    }

    /// 결제 하나가 지금도 기능을 여는가. `state` 는 구독 상태, 못 물었으면(오프라인) nil 이고 그때는 만료일로 본다.
    static func isLive(type: Product.ProductType, revoked: Bool, upgraded: Bool, expires: Date?,
                       state: Product.SubscriptionInfo.RenewalState?, now: Date = Date()) -> Bool {
        guard !revoked, !upgraded else { return false }
        switch type {
        case .nonConsumable:
            return true
        case .autoRenewable:
            if let state { return state == .subscribed || state == .inGracePeriod }
            return expires.map { $0 > now } ?? false
        default:
            return false   // 소모성(팁 · 선물)은 아무것도 열지 않는다
        }
    }
}
#endif
