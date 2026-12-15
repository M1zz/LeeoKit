//
//  LeeoPreflight.swift
//  LeeoKit
//
//  타입으로 못 막는 것을 잡아내는 감사기. 컴파일 타임 제약(계약)과 짝을 이룬다.
//
//  - 컴파일 타임: 구독인데 약관 URL 없음 → 애초에 만들 수 없다
//  - 프리플라이트: 유료 상품은 파는데 무료 사용자가 페이월에 닿을 경로가 없음 → 여기서 잡는다
//
//  실행 위치:
//      #if DEBUG
//      LeeoPreflight.report(MyAppSpec.self)     // 앱 시작 시 1회, 콘솔 경고
//      #endif
//
//      // 테스트에서 회귀 방지 (권장 — 앱마다 최소 1개 테스트를 공짜로 얻는다)
//      func testSpecIsSound() {
//          XCTAssertTrue(LeeoPreflight.audit(MyAppSpec.self).contains { $0.severity == .error } == false)
//      }
//

import Foundation

// MARK: - 결과

public struct LeeoPreflightIssue: Sendable, Equatable {
    public enum Severity: String, Sendable, Comparable {
        /// 출시하면 안 되는 상태 (심사 리젝·기능 고장으로 이어짐).
        case error
        /// 의도한 게 맞는지 확인이 필요한 상태.
        case warning
        /// 참고.
        case info

        public var symbol: String {
            switch self { case .error: return "✗"; case .warning: return "⚠︎"; case .info: return "·" }
        }

        private var rank: Int {
            switch self { case .error: return 0; case .warning: return 1; case .info: return 2 }
        }
        public static func < (a: Severity, b: Severity) -> Bool { a.rank < b.rank }
    }

    public let severity: Severity
    /// 안정적인 코드 — 테스트에서 특정 이슈만 예외 처리할 때 쓴다.
    public let code: String
    public let message: String

    public init(_ severity: Severity, _ code: String, _ message: String) {
        self.severity = severity
        self.code = code
        self.message = message
    }
}

public extension Array where Element == LeeoPreflightIssue {
    var errors: [LeeoPreflightIssue] { filter { $0.severity == .error } }
    var warnings: [LeeoPreflightIssue] { filter { $0.severity == .warning } }
    /// 출시 가능한 상태인지.
    var isReleasable: Bool { errors.isEmpty }
}

// MARK: - 감사기

public enum LeeoPreflight {

    /// 계약을 감사해 문제 목록을 돌려준다. 순수 함수 — 테스트에서 그대로 쓸 수 있다.
    public static func audit<Spec: LeeoAppSpec>(_ spec: Spec.Type) -> [LeeoPreflightIssue] {
        var issues: [LeeoPreflightIssue] = []
        let money = Spec.monetization
        let legal = Spec.legal

        // MARK: 수익모델 ↔ 페이월 정합성

        let actual = Spec.paywall
        // 소비성 크레딧은 LeeoConsumableStore 가 담당하므로 비소모성 페이월 구성이 없는 게 정상이다.
        let isCredits: Bool = { if case .credits = money { return true }; return false }()

        if money.requiresPaywall, !isCredits, actual == nil {
            issues.append(.init(.error, "paywall.missing",
                "\(money.displayName) 모델인데 페이월 구성이 없습니다. monetization 선언을 확인하세요."))
        }
        if !money.requiresPaywall, actual != nil {
            issues.append(.init(.error, "paywall.contradiction",
                "\(money.displayName) 모델인데 paywall 을 직접 선언했습니다. 둘 중 하나가 틀렸습니다 — monetization 선언만 남기세요."))
        }
        if money.requiresPaywall, !isCredits, let actual, actual.productIDs.isEmpty {
            issues.append(.init(.error, "paywall.noProducts",
                "판매 상품 ID가 비어 있습니다. 페이월을 열어도 살 수 있는 게 없습니다."))
        }
        if isCredits, money.productIDs.isEmpty {
            issues.append(.init(.error, "credits.noProducts",
                "크레딧 모델인데 판매할 소비성 상품이 없습니다."))
        }
        if let actual, !actual.entitlementIDs.isSubset(of: Set(actual.productIDs)),
           actual.entitlementIDs.isDisjoint(with: Set(actual.productIDs)) {
            issues.append(.init(.warning, "paywall.entitlementMismatch",
                "entitlementIDs 가 판매 상품과 하나도 겹치지 않습니다. 오타를 의심하세요."))
        }

        // MARK: 선물하기

        if let actual {
          let sold = Set(actual.productIDs).union(actual.entitlementIDs)
          for (index, gift) in actual.gifts.enumerated() {
            // 첫 선물은 Pro 를 연다(권한 목록). 등급 선물(`moreGifts`)은 그 등급의 판매 상품이면 된다(예: Plus 평생).
            let opens = index == 0 ? actual.entitlementIDs.contains(gift.grantsProductID) : sold.contains(gift.grantsProductID)
            if !opens {
                issues.append(.init(.error, "gift.grantsNothing",
                    "선물이 여는 상품(\(gift.grantsProductID))이 판매 · 권한 상품에 없습니다. 선물을 받아도 아무것도 안 열립니다."))
            }
            if actual.productIDs.contains(gift.productID) || actual.entitlementIDs.contains(gift.productID) {
                issues.append(.init(.error, "gift.sellsPro",
                    "선물 상품(\(gift.productID))이 productIDs/entitlementIDs 에 들어 있습니다. 선물을 산 사람 자신이 Pro 가 되고, 결제가 코드 없이 끝납니다."))
            }
            if !gift.containerIdentifier.hasPrefix("iCloud.") {
                issues.append(.init(.error, "gift.badContainer",
                    "선물 컨테이너 식별자는 iCloud. 으로 시작해야 합니다: \(gift.containerIdentifier)"))
            }
            // 선물 기간과 받는 상품의 기간이 어긋나면 허브가 엉뚱한 오퍼 코드로 묶음을 채운다
            // (예: 1년 선물인데 월 구독 → 1개월만 열림). 상품 메타데이터는 정적으로 못 읽으니 상품 ID 로 본다.
            if let period = giftTerm(ofProductID: gift.grantsProductID), period != gift.term {
                issues.append(.init(.error, "gift.termMismatch",
                    "선물 기간(\(gift.term.rawValue))과 받는 상품(\(gift.grantsProductID))의 기간(\(period.rawValue))이 다릅니다. 1개월 선물은 월 구독, 1년 선물은 연 구독, 평생 선물은 평생 상품을 열어야 합니다."))
            }
          }
          // 선물끼리 상품이나 코드 묶음이 겹치면 한 결제가 엉뚱한 묶음에서 코드를 가져간다.
          let gifts = actual.gifts
          if Set(gifts.map(\.productID)).count != gifts.count {
              issues.append(.init(.error, "gift.duplicateProduct", "선물 상품 ID 가 겹칩니다. 선물마다 상품이 따로여야 합니다."))
          }
          if Set(gifts.map { $0.resolvedPoolKey(bundleID: "") }).count != gifts.count {
              issues.append(.init(.error, "gift.sharedPool",
                  "선물끼리 오퍼 코드 묶음(poolKey)이 겹칩니다. 둘째 선물부터 poolKey 를 따로 주세요(예: \"<번들>#<받는 상품 ID>\")."))
          }
        }

        // MARK: 팁(응원)

        if let actual, let tip = actual.tipJar {
            if tip.productIDs.isEmpty {
                issues.append(.init(.error, "tip.noProducts", "팁 구성에 상품이 없습니다. 응원하기 화면이 비어 보입니다."))
            }
            let sold = Set(actual.productIDs).union(actual.entitlementIDs)
            if !sold.isDisjoint(with: tip.productIDs) {
                issues.append(.init(.error, "tip.sellsPro",
                    "팁 상품이 productIDs/entitlementIDs 에 들어 있습니다. 팁을 낸 사람이 Pro 가 됩니다."))
            }
            if let gift = actual.gifts.first(where: { tip.productIDs.contains($0.productID) }) {
                issues.append(.init(.error, "tip.isGift",
                    "선물 상품(\(gift.productID))이 팁에도 들어 있습니다. 선물 결제가 코드 없이 끝납니다."))
            }
        }

        // MARK: 로드맵

        let roadmapIDs = Spec.roadmap.map(\.id)
        if Set(roadmapIDs).count != roadmapIDs.count {
            issues.append(.init(.warning, "roadmap.duplicateID", "로드맵에 같은 id 가 두 번 있습니다. 한 항목은 한 줄이어야 합니다."))
        }
        if Spec.roadmap.contains(where: { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }) {
            issues.append(.init(.error, "roadmap.emptyTitle", "로드맵에 이름이 빈 항목이 있습니다."))
        }

        // MARK: Siri와 단축어 — 앱 안(앱 번들)에서 돌 때만 본다

        issues += shortcutIssues(in: .main)

        // MARK: 번역 — 빈칸(기준 언어가 섞여 나옴) · 서식 칸 어긋남

        issues += LeeoTranslationAudit.issues(in: .main)

        // MARK: 게이트 — 팔 물건은 있는데 살 이유가 없는 상태

        if money.hasFreeTier, money.requiresPaywall, !money.gate.hasAnyGate {
            issues.append(.init(.warning, "gate.noPath",
                "무료 사용자가 페이월에 도달할 경로가 없습니다. freeLimits 나 proOnly 를 선언하세요."))
        }
        if !money.hasFreeTier, money.gate.hasAnyGate {
            issues.append(.init(.warning, "gate.unreachable",
                "무료 사용자가 없는 모델인데 게이트 정책이 선언돼 있습니다 — 아무 효과가 없습니다."))
        }
        for (key, limit) in money.gate.freeLimits where limit <= 0 {
            issues.append(.init(.warning, "gate.zeroLimit",
                "freeLimits[\"\(key)\"] 가 \(limit) 입니다 — 무료로 아무것도 못 하는 정책이 맞나요?"))
        }
        let overlap = Set(money.gate.freeLimits.keys).intersection(money.gate.proOnly)
        if !overlap.isEmpty {
            issues.append(.init(.warning, "gate.overlappingKeys",
                "\(overlap.sorted().joined(separator: ", ")) 가 freeLimits 와 proOnly 양쪽에 있습니다 — proOnly 가 이깁니다."))
        }

        // MARK: 법적/지원 링크

        for (name, url) in [("privacyURL", legal.privacyURL), ("supportURL", legal.supportURL)] {
            if url.scheme?.lowercased() != "https" {
                issues.append(.init(.error, "legal.insecureURL", "\(name) 이 https 가 아닙니다: \(url.absoluteString)"))
            }
        }
        if legal.createsAccounts, legal.dataDeletionURL == nil {
            issues.append(.init(.error, "legal.noDeletionPath",
                "계정을 만드는 앱은 계정·데이터 삭제 경로가 심사 필수입니다 (dataDeletionURL)."))
        }
        if money.sellsSubscription, money.subscriptionTermsURL == nil {
            // 타입상 도달 불가지만, 직접 선언한 paywall 로 우회한 경우를 잡는다.
            issues.append(.init(.error, "legal.noTerms", "구독을 파는 앱은 이용약관 링크가 필수입니다."))
        }

        // MARK: 스토어 등록 / 리뷰

        if Spec.appStoreID == nil {
            issues.append(.init(.info, "store.noAppStoreID",
                "appStoreID 가 없어 '리뷰 남기기'는 시스템 평점 프롬프트로만 동작합니다."))
        }

        // MARK: 피드백

        if !Spec.feedback.containerIdentifier.hasPrefix("iCloud.") {
            issues.append(.init(.error, "feedback.badContainer",
                "CloudKit 컨테이너 식별자는 'iCloud.' 로 시작해야 합니다: \(Spec.feedback.containerIdentifier)"))
        }
        if !Spec.developerEmail.contains("@") {
            issues.append(.init(.error, "feedback.badEmail", "developerEmail 형식이 올바르지 않습니다."))
        }

        // MARK: 관측성

        if Spec.analytics is LeeoNoopAnalytics {
            issues.append(.init(.warning, "analytics.noSink",
                "분석 싱크가 없습니다 — 페이월 노출·구매 전환을 아무도 보고 있지 않습니다. "
                + "LeeoUsageAnalytics(spec:) 만 꽂아도 됩니다."))
        }

        // MARK: 완성도 선언

        let unknown = LeeoCapability.allCases.filter {
            if case .unknown = Spec.capabilities[$0] { return !$0.isDerivable }
            return false
        }
        if !unknown.isEmpty {
            issues.append(.init(.info, "capabilities.unknown",
                "완성도 체크리스트에서 아직 판단하지 않은 항목이 \(unknown.count)개 있습니다."))
        }

        return issues.sorted { $0.severity < $1.severity }
    }

    /// 모든 LeeoKit 앱은 Siri · 단축어에 나올 App Shortcuts 를 갖고, 그 이름이 앱의 모든 언어로 번역돼 있어야 한다.
    /// 앱 번들(.app)이 아닌 곳(패키지 테스트 등)에서는 볼 것이 없어 건너뛴다. 손목 앱은 대상이 아니다.
    static func shortcutIssues(in bundle: Bundle) -> [LeeoPreflightIssue] {
        #if os(watchOS)
        return []
        #else
        guard bundle.bundleURL.pathExtension == "app" else { return [] }
        let shortcuts = LeeoShortcuts.load(from: bundle)
        guard !shortcuts.isEmpty else {
            return [.init(.error, "shortcuts.missing",
                "Siri · 단축어에 나올 App Shortcuts 가 없습니다. AppShortcutsProvider 를 하나 만드세요 — "
                + "설정의 'Siri와 단축어' 줄은 LeeoSupportSection 이 저절로 답니다.")]
        }
        let untranslated: [LeeoPreflightIssue] = LeeoShortcuts.untranslatedTitles(in: bundle, shortcuts: shortcuts)
            .sorted { $0.key < $1.key }
            .map { key, languages in
                .init(.error, "shortcuts.untranslated",
                      "단축어 이름 '\(key)' 이 \(languages.joined(separator: ", ")) 로 번역돼 앱에 묶이지 않았습니다 — "
                      + "단축어 앱에 키가 그대로 나옵니다. 번역 파일(Localizable.xcstrings)이 앱 타겟에 들어 있는지 보세요.")
            }
        return untranslated + intentGapIssues(metadata: LeeoShortcuts.metadata(in: bundle) ?? [:])
        #endif
    }

    /// Siri · 단축어로 할 수 있는 일의 빈틈 — 경고만 한다(배포를 막지 않는다).
    /// 빌드 결과(`extract.actionsdata`)에 적힌 것만 본다. 판단할 칸이 없는 인텐트가 하나라도 있으면 그 점검은 건너뛴다.
    static func intentGapIssues(metadata root: [String: Any]) -> [LeeoPreflightIssue] {
        let auto = root["autoShortcuts"] as? [[String: Any]] ?? []
        let actions = root["actions"] as? [String: [String: Any]] ?? [:]
        guard !auto.isEmpty else { return [] }
        var issues: [LeeoPreflightIssue] = []

        // 앱을 여는 인텐트: openAppWhenRun 이 참이거나 OpenIntent(시스템 프로토콜 OpenEntity).
        func opensApp(_ action: [String: Any]) -> Bool? {
            if let protocols = action["systemProtocols"] as? [String],
               protocols.contains(where: { $0.hasSuffix(".OpenEntity") }) { return true }
            return action["openAppWhenRun"] as? Bool
        }
        let shortcutActions = auto.map { ($0["actionIdentifier"] as? String).flatMap { actions[$0] } }
        if shortcutActions.allSatisfy({ $0.flatMap(opensApp) == true }) {
            issues.append(.init(.warning, "intents.openOnly",
                "단축어가 모두 앱을 열기만 합니다 — Siri 에게 말해도 앱 밖에서 끝나는 일이 없습니다. "
                + "앱을 열지 않고 답하거나 기록하는 인텐트를 하나 더하세요."))
        }

        // 말 속 고를 칸: `${applicationName}` 말고 `${매개변수}` 가 든 문장.
        let phrases = auto.flatMap { ($0["phraseTemplates"] as? [[String: Any]] ?? []).compactMap { $0["key"] as? String } }
        if !phrases.isEmpty, !phrases.contains(where: hasParameterPlaceholder) {
            issues.append(.init(.warning, "intents.noParameterPhrase",
                "단축어 문장에 고를 칸(${매개변수})이 없습니다 — \"OO 열어 줘\" 처럼 한 번에 말할 수 없습니다. "
                + "AppEnum · AppEntity 매개변수를 문장에 넣어 보세요."))
        }

        // 값 돌려주기: outputType 이 있으면 ReturnsValue — 다음 단축어 동작으로 이어 쓸 수 있다.
        // 돌려주지 않으면 빌드가 outputType 칸을 아예 빼므로, 결과 칸(outputFlags)이 적힌 인텐트만 판단한다.
        let outputs: [Bool?] = actions.values.map { action in
            guard action["outputFlags"] != nil else { return nil }
            return action["outputType"].map { !($0 is NSNull) } ?? false
        }
        if !outputs.isEmpty, outputs.allSatisfy({ $0 == false }) {
            issues.append(.init(.warning, "intents.noReturnValue",
                "값을 돌려주는 인텐트가 없습니다 — 단축어 앱에서 결과를 다음 동작으로 이어 쓸 수 없습니다. "
                + "결과를 ReturnsValue 로도 돌려주세요."))
        }
        return issues
    }

    /// `${applicationName}` 이 아닌 `${…}` 자리가 있는지.
    static func hasParameterPlaceholder(_ phrase: String) -> Bool {
        var rest = phrase[...]
        while let open = rest.range(of: "${") {
            guard let close = rest[open.upperBound...].firstIndex(of: "}") else { return false }
            if rest[open.upperBound..<close] != "applicationName" { return true }
            rest = rest[rest.index(after: close)...]
        }
        return false
    }

    /// 상품 ID 에 적힌 기간. `app.pro.monthly` · `app.pro.1monthly` → 1개월, `app.plus.yearly` · `.annual` → 1년,
    /// `app.pro.lifetime` → 평생. 기간 낱말이 없거나 둘 이상이면 nil(모른다 — 감사하지 않는다).
    static func giftTerm(ofProductID id: String) -> LeeoGiftTerm? {
        let words = Set(id.lowercased().split { !$0.isLetter }.map(String.init))
        let found: [LeeoGiftTerm] = [
            words.isDisjoint(with: ["month", "monthly", "months"]) ? nil : .month,
            words.isDisjoint(with: ["year", "yearly", "years", "annual", "annually"]) ? nil : .year,
            words.isDisjoint(with: ["lifetime", "forever"]) ? nil : .lifetime,
        ].compactMap { $0 }
        return found.count == 1 ? found[0] : nil
    }

    /// 런타임 사용량까지 함께 본다 — 계약은 맞는데 **실제로 호출하지 않은** 경우를 잡는다.
    /// (예: 리뷰 장치를 계약상 갖췄지만 `registerLaunch()` 를 한 번도 부르지 않아 영원히 안 뜨는 상태)
    public static func runtimeAudit<Spec: LeeoAppSpec>(
        _ spec: Spec.Type,
        engagement: LeeoEngagement = .shared
    ) -> [LeeoPreflightIssue] {
        var issues = audit(spec)
        let live = LeeoKit.activation

        if !live.engagement, engagement.launchCount == 0 {
            issues.append(.init(.error, "bootstrap.missing",
                "LeeoKit.bootstrap(_:) 이 호출되지 않았습니다 — 계약은 채웠지만 아무것도 켜지지 않은 상태입니다."))
        }
        if !live.diagnostics {
            issues.append(.init(.warning, "diagnostics.off",
                "크래시·행 진단이 꺼져 있습니다 — 사용자가 겪는 크래시를 아무도 보고 있지 않습니다."))
        }
        if !live.remoteFlags {
            issues.append(.init(.info, "flags.off",
                "원격 킬스위치가 없습니다 — 사고가 나면 심사를 통과할 때까지 손쓸 방법이 없습니다."))
        }
        return issues.sorted { $0.severity < $1.severity }
    }

    /// DEBUG 빌드에서 콘솔로 결과를 출력한다. 릴리즈 빌드에서는 아무 일도 하지 않는다.
    public static func report<Spec: LeeoAppSpec>(
        _ spec: Spec.Type,
        engagement: LeeoEngagement = .shared
    ) {
        #if DEBUG
        let issues = runtimeAudit(spec, engagement: engagement)
        guard !issues.isEmpty else {
            print("✓ [LeeoPreflight] \(Spec.appName) — 문제 없음")
            return
        }
        print("── [LeeoPreflight] \(Spec.appName) ──")
        for issue in issues {
            print("  \(issue.severity.symbol) [\(issue.code)] \(issue.message)")
        }
        #endif
    }
}
