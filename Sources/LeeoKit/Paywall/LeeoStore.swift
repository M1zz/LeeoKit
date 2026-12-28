//
//  LeeoStore.swift
//  LeeoKit
//
//  StoreKit 2 를 감싼 인앱 결제 코어(비소비성/구독). 상품 로드 · 구매 · 복원 · 권한(entitlement)
//  추적을 한 곳에서 처리하고, 앱은 `hasPro` 만 관찰하면 된다. 앱마다 반복되던
//  StoreManager 보일러플레이트(트랜잭션 리스너·검증·캐시)를 여기로 흡수한다.
//
//  각 앱이 실제로 필요로 하던 것들을 옵션으로 흡수:
//   - 오프라인 즉시 잠금 해제  : config.cacheSuiteName (앱 그룹) 에 권한 캐시
//   - 개발/샌드박스/맥앱 언락    : unlockOverride 로 앱이 정책을 주입 (true=해제, false=강제잠금)
//   - 유료→프리 전환 그랜드파더링: grandfather 로 앱이 판정(AppTransaction/사용흔적 등)
//   - 외부 트랜잭션(환불·가족공유·타기기): 상시 리스너가 자동 반영
//
//  사용 예:
//      // 앱 전역에서 한 번 생성해 주입
//      @StateObject private var store = LeeoStore(config: MyAppSpec.paywall!)
//      WindowGroup { RootView().environmentObject(store) }
//      // 어디서든:  if store.hasPro { ... } else { showPaywall = true }
//
//  페이월 UI 만 필요하면 LeeoPaywallView 가 내부에서 스토어를 스스로 만든다.
//

import Foundation
#if os(visionOS)
import UIKit
#endif
#if canImport(StoreKit)
import StoreKit
#endif

@MainActor
public final class LeeoStore: ObservableObject {
    /// 로드된 판매 상품 (config.productIDs 순서를 따른다).
    @Published public private(set) var products: [Product] = []

    /// 현재 유효한 권한을 가진 상품 ID 집합 (환불/만료/취소는 제외).
    /// 받은 선물이 있으면 그 선물이 여는 상품 ID(`LeeoGiftConfig.grantsProductID`)도 들어 있다.
    /// 그래서 앱은 산 것과 받은 것을 가리지 않고 이 집합 하나로 판정하면 된다.
    @Published public private(set) var purchasedProductIDs: Set<String> = []

    /// StoreKit 이 말하는 권한만 (선물 제외). 캐시에는 이것만 적는다.
    private var storeKitOwned: Set<String> = []

    /// 상품 로딩 중 여부.
    @Published public private(set) var isLoadingProducts = false

    /// 구매 진행 중인 상품 ID (버튼 스피너 표시용). 없으면 nil.
    @Published public private(set) var purchasingProductID: String?

    /// 복원 진행 중 여부.
    @Published public private(set) var isRestoring = false

    /// 마지막 오류 메시지 (사용자 노출용). 성공 흐름에서 nil 로 지워진다.
    @Published public var lastError: String?

    /// 유료→프리 전환 시 기존 구매자 보호(그랜드파더링)로 권한을 부여받았는지.
    @Published public private(set) var isGrandfathered = false

    /// 프로/유료 권한 보유 여부.
    /// unlockOverride(개발/샌드박스/맥앱) → 그랜드파더링 → 실제 구매 순으로 판정한다.
    public var hasPro: Bool {
        if let forced = unlockOverride?() { return forced }
        if isGrandfathered { return true }
        return !purchasedProductIDs.isDisjoint(with: config.entitlementIDs)
    }

    public let config: LeeoPaywallConfig

    /// Pro 선물하기 엔진 (`config.gift` 가 있을 때만). 받은 선물은 `purchasedProductIDs` 에 합쳐진다.
    public let gift: LeeoGiftStore?
    /// 파는 선물 전부(첫째가 `gift`). 등급마다 하나씩(`LeeoPaywallConfig.moreGifts`).
    public let gifts: [LeeoGiftStore]

    /// 팁(응원) 엔진 (`config.tipJar` 가 있을 때만). 권한과 상관없다.
    public let tipJar: LeeoTipJar?

    /// 받은 선물로 Pro 가 열려 있는가 (산 것은 아니다).
    public var isGifted: Bool { gifts.contains { $0.redeemed != nil } }

    /// 현재 권한을 반영한 게이트 판정기 — "지금 페이월을 띄워야 하나"의 답을 준다.
    /// 정책은 계약(`LeeoMonetization`)에서 오고, 권한은 이 스토어가 안다.
    ///
    ///     switch store.gate.evaluate("memo", current: memos.count) {
    ///     case .allowed:                 save()
    ///     case .allowedNearLimit(let n): save(); toast("무료 \(n)개 남음")
    ///     case .blocked(let reason):     showPaywall(reason)
    ///     }
    public var gate: LeeoGate {
        LeeoGate(policy: config.gate, hasPro: hasPro, tierIndex: currentTierIndex)
    }

    /// 가진 유료 등급의 순번 (`config.gate.tiers`). 등급을 안 쓰거나 아무것도 없으면 nil.
    /// 강제 해제 · 그랜드파더링 · 등급에 없는 권한 상품은 가장 높은 등급으로 본다.
    public var currentTierIndex: Int? {
        let tiers = config.gate.tiers
        guard !tiers.isEmpty, hasPro else { return nil }
        if unlockOverride?() == true || isGrandfathered { return tiers.count - 1 }
        return config.gate.tierIndex(owning: purchasedProductIDs) ?? tiers.count - 1
    }

    /// 가진 유료 등급. 등급을 안 쓰거나 아무것도 없으면 nil.
    public var currentTier: LeeoTier? { currentTierIndex.map { config.gate.tiers[$0] } }

    /// 앱이 주입하는 언락 정책. true=강제 해제(개발/맥앱), false=강제 잠금(페이월 테스트), nil=정상 판정.
    private let unlockOverride: (@MainActor () -> Bool?)?
    /// 앱이 주입하는 그랜드파더링 판정 (구매가 없을 때 1회 확인, 결과 캐시).
    private let grandfather: (@MainActor () async -> Bool)?

    private let defaults: UserDefaults
    private let cacheKeyOwned: String
    private let cacheKeyGrandfather: String
    private var grandfatherChecked = false
    private var updatesListener: Task<Void, Never>?

    /// - Parameters:
    ///   - config: 상품/캐시 구성. 보통 `MyAppSpec.paywall!` 를 넘긴다.
    ///   - unlockOverride: 개발/샌드박스/맥앱 등에서 권한을 강제할 정책 (없으면 실제 구매만).
    ///   - grandfather: 유료→프리 전환 기존 사용자에게 Pro 를 부여할 판정 (없으면 미적용).
    public init(
        config: LeeoPaywallConfig,
        unlockOverride: (@MainActor () -> Bool?)? = nil,
        grandfather: (@MainActor () async -> Bool)? = nil
    ) {
        self.config = config
        self.unlockOverride = unlockOverride
        self.grandfather = grandfather
        let defaults = config.cacheSuiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        self.defaults = defaults
        // 캐시 키를 상품 ID 로 네임스페이스화 — 한 앱/한 suite 에 LeeoStore 가 여러 개(구독·팩·프리미엄 등)
        // 있어도 서로의 캐시를 덮어쓰지 않는다. (이 캐시는 StoreKit 에서 재도출 가능한 값이라 키가 바뀌어도 손실 없음.)
        let ns = Self.namespace(for: config.productIDs)
        self.cacheKeyOwned = "leeo.paywall.owned." + ns
        self.cacheKeyGrandfather = "leeo.paywall.grandfathered." + ns

        // 받은 선물도 같은 suite 에 둔다 (확장 · 위젯이 같은 Pro 를 본다).
        self.gifts = config.gifts.map { LeeoGiftStore(config: $0, defaults: defaults) }
        self.gift = gifts.first
        self.tipJar = config.tipJar.map { LeeoTipJar(config: $0, defaults: defaults) }

        // 네트워크 응답 전까지는 마지막으로 알던 권한으로 시작해 기능 깜빡임을 막는다.
        if let cached = defaults.array(forKey: cacheKeyOwned) as? [String] {
            storeKitOwned = Set(cached)
        }
        isGrandfathered = defaults.bool(forKey: cacheKeyGrandfather)
        applyOwned()
        Self.live.append(Weak(self))

        for gift in gifts {
            // 이미 산 사람은 선물을 받지 않는다 (코드를 다른 사람에게 넘기게 둔다).
            gift.alreadyEntitled = { [weak self] in
                guard let self else { return false }
                return self.isGrandfathered || !self.storeKitOwned.isDisjoint(with: self.config.entitlementIDs)
            }
            gift.onChange = { [weak self] in self?.applyOwned(); self?.celebrateIfPaid() }
            #if canImport(StoreKit)
            // 선물도 후원으로 쌓인다. 소모성이라 `Transaction.all` 에 남지 않아 결제가 들어올 때 적는다.
            gift.onPaid = { [weak self] tx in await self?.tipJar?.recordPayment(tx) }
            #endif
        }

        // 앱 실행 중 발생하는 트랜잭션 갱신(다른 기기 구매·환불·가족 공유)을 항상 반영.
        updatesListener = Self.makeListener(store: self, giftProductIDs: Set(config.gifts.map(\.productID)),
                                            tipProductIDs: Set(config.tipJar?.productIDs ?? []))
        Task {
            await refreshEntitlements()
            #if canImport(StoreKit)
            // 상품부터 모두 불러온다. 밀린 선물 결제를 마저 처리하는 일(`resumePending`)은 iCloud 를 기다리느라
            // 오래 걸릴 수 있어서, 선물마다 차례로 하면 뒤 선물(Plus)의 상품이 그동안 비어 설정 줄이 서지 않았다.
            for gift in gifts { await gift.loadProduct() }
            for gift in gifts { await gift.resumePending() }   // 결제는 됐는데 코드를 못 만든 선물
            if let tipJar {
                await tipJar.loadProducts()  // 설정의 '응원하기' 줄은 상품이 있어야 선다
                await tipJar.resumePending()
            }
            #endif
            for gift in gifts { await gift.refresh() }
        }
    }

    deinit { updatesListener?.cancel() }

    // MARK: - 앱이 만든 스토어들

    private struct Weak { weak var store: LeeoStore?; init(_ s: LeeoStore) { store = s } }
    private static var live: [Weak] = []

    /// 이 앱이 만들어 둔 스토어 전부(살아 있는 것). 할인 배너처럼 앱 코드 밖에서 권한 · 상품을 볼 때 쓴다.
    static var all: [LeeoStore] {
        live.removeAll { $0.store == nil }
        return live.compactMap(\.store)
    }

    // MARK: - 상품 로드

    /// config.productIDs 에 해당하는 상품을 App Store 에서 불러온다.
    public func loadProducts() async {
        #if canImport(StoreKit)
        guard !isLoadingProducts else { return }
        // 상품이 App Store Connect 에서 하나씩 전파되므로, 일부만 온 동안엔 다시 시도한다.
        guard products.count < config.productIDs.count else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let fetched = try await Product.products(for: config.productIDs)
            let order = Dictionary(uniqueKeysWithValues: config.productIDs.enumerated().map { ($1, $0) })
            products = fetched.sorted { (order[$0.id] ?? .max) < (order[$1.id] ?? .max) }
            if products.isEmpty {
                lastError = L("판매 중인 상품을 찾지 못했어요.", comment: "Paywall: no products found")
            } else {
                lastError = nil
            }
        } catch {
            lastError = error.localizedDescription
        }
        #endif
    }

    // MARK: - 구매 / 복원

    /// 상품을 구매한다. 성공(권한 획득)하면 true.
    ///
    /// ⚠️ SwiftUI 화면에서는 `purchase(_:using:)`에 `@Environment(\.purchase)`를 넘길 것.
    ///    이 판은 결제 시트를 띄울 창을 StoreKit이 짐작하게 두는데, 창이 여럿일 수 있는
    ///    아이패드에서는 그 짐작이 빗나가 결제가 오류로 끝난다 (심사에서 2.1(b)로 거절됨).
    @discardableResult
    public func purchase(_ product: Product) async -> Bool {
        #if canImport(StoreKit)
        return await purchase(product) { try await $0.leeoPurchase() }
        #else
        return false
        #endif
    }

    #if canImport(StoreKit)
    /// 상품을 구매한다 — 결제 시트를 **어느 창에 띄울지 아는 쪽**이 실제 구매를 맡는다.
    ///
    /// SwiftUI: `@Environment(\.purchase) var purchaseAction` 를 잡고
    /// `store.purchase(product) { try await purchaseAction($0) }` 로 부른다.
    /// 성공·취소·승인 대기·실패의 갈래와 퍼널 이벤트는 `purchase(_:)`와 같다.
    @discardableResult
    public func purchase(_ product: Product,
                         using action: (Product) async throws -> Product.PurchaseResult) async -> Bool {
        guard purchasingProductID == nil else { return false }
        purchasingProductID = product.id
        lastError = nil
        LeeoAnalyticsCenter.track(.purchaseStarted(productID: product.id))
        defer { purchasingProductID = nil }
        do {
            let result = try await action(product)
            switch result {
            case .success(let verification):
                guard let transaction = Self.verified(verification) else {
                    lastError = L("구매를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.", comment: "Paywall: unverified purchase")
                    LeeoAnalyticsCenter.track(.purchaseFailed(productID: product.id, reason: "unverified"))
                    return false
                }
                await transaction.finish()
                // 권한을 아직 한 번도 안 읽은 새 스토어(결제 화면이 만든 것)라도 '방금 샀다' 로 축하하게 지금 단계를 적어 둔다.
                if lastPaidLevel == nil { lastPaidLevel = paidLevel }
                await refreshEntitlements()
                // 돈이 확인됐으면 완료다 — Plus 처럼 Pro 가 아닌 결제도 센다(예전에는 완료도 실패도 안 남아 사라졌다).
                LeeoAnalyticsCenter.track(.purchaseCompleted(productID: product.id))
                return hasPro
            case .userCancelled:
                LeeoAnalyticsCenter.track(.purchaseFailed(productID: product.id, reason: "cancelled"))
                return false
            case .pending:
                lastError = L("구매가 승인 대기 중이에요. 승인되면 자동으로 반영됩니다.", comment: "Paywall: pending purchase")
                LeeoAnalyticsCenter.track(.purchaseFailed(productID: product.id, reason: "pending"))
                return false
            @unknown default:
                LeeoAnalyticsCenter.track(.purchaseFailed(productID: product.id, reason: "unknown"))
                return false
            }
        } catch {
            lastError = error.localizedDescription
            LeeoAnalyticsCenter.track(.purchaseFailed(productID: product.id, reason: Self.failureReason(error)))
            return false
        }
    }

    /// 결제 오류를 통계에 남길 짧은 이름 — `error.networkError`, `error.productUnavailable`, `error.SKErrorDomain2`.
    /// "error" 하나로는 망 문제인지, 그 나라에서 안 파는 상품인지, 결제가 막힌 기기인지 가를 수 없다.
    static func failureReason(_ error: Error) -> String {
        if error is StoreKitError || error is Product.PurchaseError {
            return "error." + String(describing: error).prefix { $0.isLetter || $0.isNumber }
        }
        let ns = error as NSError
        return "error.\(ns.domain.split(separator: ".").last ?? "")\(ns.code)"
    }
    #endif

    /// 첫 상품(보통 대표 상품)을 구매하는 편의 메서드. 상품이 없으면 먼저 로드한다.
    @discardableResult
    public func purchasePrimary() async -> Bool {
        if products.isEmpty { await loadProducts() }
        guard let product = products.first else {
            lastError = L("상품을 불러오지 못했어요.", comment: "Paywall: load failed")
            return false
        }
        return await purchase(product)
    }

    /// 이전 구매를 복원한다 (App Store 계정 동기화 후 권한 재확인).
    public func restore() async {
        #if canImport(StoreKit)
        guard !isRestoring else { return }
        isRestoring = true
        lastError = nil
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            // sync 실패해도 currentEntitlements 는 확인해 본다 (이미 캐시된 권한이 있을 수 있음).
            lastError = error.localizedDescription
        }
        grandfatherChecked = false   // 동기화로 영수증이 갱신됐으니 그랜드파더링도 다시 확인
        await refreshEntitlements()
        for gift in gifts { await gift.refresh() }   // 다른 기기에서 받은 선물도 다시 찾는다
        LeeoAnalyticsCenter.track(.purchaseRestored(restored: hasPro))
        #endif
    }

    // MARK: - 권한 판정

    /// 현재 유효한 모든 권한을 다시 훑어 상태를 갱신하고 캐시한다.
    public func refreshEntitlements() async {
        #if canImport(StoreKit)
        var owned: Set<String> = []
        var holdings: [LeeoEntitlementFlags.Holding] = []
        for result in await LeeoOwnedPurchases.current().results {
            guard let transaction = Self.verified(result), transaction.revocationDate == nil else { continue }
            owned.insert(transaction.productID)
            // 유료 등급을 여는 상품만 결제로 센다 — 응원 · 선물 상품은 아무것도 열지 않는다.
            guard config.productIDs.contains(transaction.productID) || config.entitlementIDs.contains(transaction.productID)
            else { continue }
            holdings.append(LeeoEntitlementFlags.holding(
                familyShared: transaction.ownershipType == .familyShared,
                isFree: transaction.offerType != nil && transaction.price == 0,
                isIntroductory: transaction.offerType == .introductory))
        }
        storeKitOwned = owned
        applyOwned()

        // 실제 구매가 없을 때만 그랜드파더링을 (앱 정책에 따라) 1회 확인한다.
        let entitledNow = !owned.isDisjoint(with: config.entitlementIDs)
        if !entitledNow, !isGrandfathered, !grandfatherChecked, let grandfather {
            grandfatherChecked = true
            if await grandfather() { isGrandfathered = true }
        }

        // 캐시: override 는 매 실행 즉시 재평가되므로 캐시하지 않는다.
        defaults.set(Array(owned), forKey: cacheKeyOwned)
        defaults.set(isGrandfathered, forKey: cacheKeyGrandfather)

        // 익명 사용 스냅샷에 실을 결제 표시. 아무 권한도 열지 않는 곁 스토어는 말하지 않는다.
        // 받은 선물로 열린 것은 StoreKit 결제가 아니다 — 돈 없이 열린 것으로 센다.
        if Self.speaksForMembership(config), unlockOverride?() == nil {
            let gifted = !purchasedProductIDs.subtracting(owned).isDisjoint(with: config.entitlementIDs)
            LeeoEntitlementFlags.note(LeeoEntitlementFlags.metrics(holdings: holdings,
                                                                   openWithoutBuying: isGrandfathered || gifted))
        }

        // 구독 갱신 · 평생 구매도 후원으로 쌓인다(팁 장부가 있는 앱만).
        await tipJar?.countPurchases()
        #endif
        celebrateIfPaid()
    }

    // MARK: - 축하 · 감사 (LeeoCelebration)

    /// 이 실행에서 마지막으로 본 유료 단계(0=무료, 1부터 등급). nil 이면 아직 권한을 한 번도 안 읽었다.
    private var lastPaidLevel: Int?
    private var paidLevel: Int { hasPro ? (currentTierIndex ?? 0) + 1 : (lowerTierIndex.map { $0 + 1 } ?? 0) }

    /// Pro 권한은 없지만 `gate.tiers` 에 적힌 아래 등급(Plus) 상품을 가졌을 때 그 등급의 순번.
    /// 권한(`hasPro`)은 열지 않는다 — 회원 카드 · 감사에만 쓴다. 없으면 Plus 만 산 사람은 카드가 아예 안 떴다.
    private var lowerTierIndex: Int? {
        Self.lowerTierIndex(config.gate, owned: purchasedProductIDs, hasPro: hasPro)
    }

    static func lowerTierIndex(_ gate: LeeoGatePolicy, owned: Set<String>, hasPro: Bool) -> Int? {
        hasPro ? nil : gate.tierIndex(owning: owned)
    }

    /// 유료면 알린다 — 이 실행에서 단계가 올랐으면 축하, 아니면(이미 유료) 등급마다 한 번 감사.
    /// 개발 · 맥 강제 해제는 산 게 아니라서 건너뛴다.
    private func celebrateIfPaid() {
        let level = paidLevel
        defer { lastPaidLevel = level }
        guard unlockOverride?() != true, Self.speaksForMembership(config) else { return }
        // 권한을 다 읽었는데 유료가 아니면(구독이 끝남) 회원 카드의 요금제를 지운다.
        guard level > 0 else { return LeeoMembership.shared.notePlan(id: nil, name: nil) }
        let tier = (currentTier ?? lowerTierIndex.map { config.gate.tiers[$0] }).map { (id: $0.id, name: $0.name) }
            ?? Self.tierFromProducts(purchasedProductIDs)
        LeeoCelebration.shared.noteOwned(tierID: tier.id,
                                         tierName: tier.name,
                                         justNow: lastPaidLevel.map { level > $0 } ?? false)
    }

    /// 이 스토어가 회원 카드의 요금제를 말해도 되는가. 아무 권한도 열지 않는 곁 스토어(필터 팩 · 낱개 상품만 파는 두 번째
    /// `LeeoStore`, `entitlementIDs: []`)는 늘 '무료' 로 읽혀서, 말하게 두면 요금제 스토어가 적은 Pro 카드를 지운다(한땀).
    static func speaksForMembership(_ config: LeeoPaywallConfig) -> Bool { !config.entitlementIDs.isEmpty }

    /// 등급을 `gate.tiers` 로 적지 않은 앱은 산 상품 ID 의 낱말(`…plus.monthly`, `…pro.yearly`)로 등급을 본다.
    /// 가장 높은 것을 고르고, 낱말이 없으면(예: "month") Pro 다.
    static func tierFromProducts(_ productIDs: Set<String>) -> (id: String, name: String) {
        let words = Set(productIDs.flatMap { $0.lowercased().split(whereSeparator: { ".-_".contains($0) }).map(String.init) })
        if words.contains("max") { return ("max", "Max") }
        if words.contains("pro") { return ("pro", "Pro") }
        if words.contains("plus") { return ("plus", "Plus") }
        return ("pro", "Pro")
    }

    // MARK: - 내부

    /// StoreKit 권한 + 받은 선물.
    private func applyOwned() {
        let merged = gifts.reduce(storeKitOwned) { $0.union($1.grantedProductIDs) }
        if merged != purchasedProductIDs { purchasedProductIDs = merged }
    }

    #if canImport(StoreKit)
    /// 그 결제의 상품을 파는 선물 엔진에 넘긴다(등급마다 엔진이 따로다).
    private func handleGift(_ update: VerificationResult<Transaction>) async {
        guard case .verified(let tx) = update else { return }
        await gifts.first { $0.config.productID == tx.productID }?.handle(update: update)
    }

    private func handleTip(_ update: VerificationResult<Transaction>) async {
        await tipJar?.handle(update: update)
    }
    #endif

    /// 상품 ID 집합에서 안정적인(실행 간 동일) 짧은 네임스페이스를 만든다 — 캐시 키 충돌 방지용.
    /// Swift 의 Hasher 는 실행마다 시드가 달라 못 쓰므로 FNV-1a 로 직접 계산한다.
    nonisolated private static func namespace(for ids: [String]) -> String {
        let joined = ids.sorted().joined(separator: ",")
        var hash: UInt64 = 1469598103934665603   // FNV-1a offset basis
        for byte in joined.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return String(hash, radix: 36)
    }

    #if canImport(StoreKit)
    /// 서명 검증을 통과한 트랜잭션만 꺼낸다 (변조/미검증은 버림).
    nonisolated private static func verified<T>(_ result: VerificationResult<T>) -> T? {
        switch result {
        case .verified(let safe): return safe
        case .unverified: return nil
        }
    }

    /// 앱 생존 기간 동안 트랜잭션 갱신을 수신해 권한을 반영하는 리스너.
    private static func makeListener(store: LeeoStore, giftProductIDs: Set<String>,
                                     tipProductIDs: Set<String>) -> Task<Void, Never> {
        Task.detached {
            for await update in Transaction.updates {
                guard let transaction = verified(update) else { continue }
                // 선물 결제는 코드를 올린 뒤에 끝내야 한다. 여기서 끝내면 돈만 받고 코드가 없다.
                if giftProductIDs.contains(transaction.productID) {
                    await store.handleGift(update)
                    continue
                }
                // 팁은 권한이 아니다. 세고 끝낸다(권한을 다시 읽을 일이 없다).
                if tipProductIDs.contains(transaction.productID) {
                    await store.handleTip(update)
                    continue
                }
                await transaction.finish()
                await store.refreshEntitlements()
            }
        }
    }
    #else
    private static func makeListener(store: LeeoStore, giftProductIDs: Set<String>,
                                     tipProductIDs: Set<String>) -> Task<Void, Never> { Task {} }
    #endif
}

#if canImport(StoreKit)
extension Product {
    /// 창을 모르는 쪽에서 부르는 구매. visionOS 는 `purchase()` 가 없어
    /// 앞에 있는 창 장면을 찾아 `purchase(confirmIn:)` 으로 보낸다.
    func leeoPurchase() async throws -> PurchaseResult {
        #if os(visionOS)
        let scene = await MainActor.run {
            UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }
                ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        }
        guard let scene else { throw StoreKitError.unknown }
        return try await purchase(confirmIn: scene)
        #else
        return try await purchase()
        #endif
    }
}
#endif
