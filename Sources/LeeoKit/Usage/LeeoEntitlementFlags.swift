//
//  LeeoEntitlementFlags.swift
//  LeeoKit
//
//  익명 사용 스냅샷에 싣는 결제 표시. `LeeoStore` 가 권한을 읽을 때마다 적어 두고,
//  `LeeoUsageReporter` 가 스냅샷마다 저절로 싣는다 — 앱이 할 일은 없다.
//
//  이것이 없던 때에는 허브가 그 설치가 돈을 냈는지 알 수 없어서, 유료 · 무료를 가르는 숫자
//  (유료 팬 · 무료 팬 등)에서 LeeoKit 앱의 설치가 전부 "모름" 이었다.
//
//  허브 규약 (FeedbackHubViewer `EntitlementFlag`) — 셋 가운데 많아야 하나만 켠다:
//   · flag.isPaid   — 지금 유효한 결제가 있다. 이것만이 매출과 이어진다.
//   · flag.isTrial  — 무료 체험 중이다. 아직 내지 않았다.
//   · flag.isComped — 돈을 내지 않고 열려 있다 (가족 공유 · 무료 코드 · 받은 선물 · 옛 사용자 대우).
//

import Foundation

public enum LeeoEntitlementFlags {

    /// 유료 상품 하나를 어떻게 갖고 있는가.
    public enum Holding: Equatable, Sendable {
        /// 돈을 내고 샀다.
        case bought
        /// 무료 체험 중이다.
        case trial
        /// 돈을 내지 않고 받았다.
        case comped
    }

    /// 스냅샷에 실을 값. 결제가 하나라도 있으면 결제, 없고 체험이 있으면 체험, 그것도 없고 돈 없이 열렸으면 무상.
    /// - Parameter openWithoutBuying: 상품 없이도 유료 기능이 열려 있다 (옛 사용자 대우 등).
    public static func metrics(holdings: [Holding], openWithoutBuying: Bool = false) -> [String: Double] {
        let paid = holdings.contains(.bought)
        let trial = !paid && holdings.contains(.trial)
        let comped = !paid && !trial && (holdings.contains(.comped) || openWithoutBuying)
        return ["flag.isPaid": paid ? 1 : 0, "flag.isTrial": trial ? 1 : 0, "flag.isComped": comped ? 1 : 0]
    }

    /// 결제 한 건을 읽는다.
    /// - Parameters:
    ///   - familyShared: 가족이 산 것을 함께 쓴다.
    ///   - isFree: 이번 기간에 낸 돈이 0 이다 (체험 · 무료 코드).
    ///   - isIntroductory: 첫 구독 혜택으로 들어왔다.
    public static func holding(familyShared: Bool, isFree: Bool, isIntroductory: Bool) -> Holding {
        if familyShared { return .comped }
        if isFree { return isIntroductory ? .trial : .comped }
        return .bought
    }

    // MARK: - 적어 두기

    static let key = "leeo.entitlement.flags"

    /// 마지막으로 읽은 값. 권한을 한 번도 읽지 않았으면 비어 있다 — 모르는 것을 무료라고 보내지 않는다.
    static func current(_ defaults: UserDefaults = .standard) -> [String: Double] {
        defaults.dictionary(forKey: key) as? [String: Double] ?? [:]
    }

    /// 값이 바뀌었을 때 부른다. `bootstrap` 이 스냅샷을 바로 다시 보내는 데 쓴다.
    nonisolated(unsafe) static var onChange: (@Sendable () -> Void)?

    /// `LeeoStore` 가 권한을 읽을 때마다 부른다. 바뀌었으면 true.
    @discardableResult
    static func note(_ metrics: [String: Double], defaults: UserDefaults = .standard) -> Bool {
        guard metrics != current(defaults) else { return false }
        defaults.set(metrics, forKey: key)
        onChange?()
        return true
    }
}
