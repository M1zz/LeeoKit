//
//  LeeoAnalytics.swift
//  LeeoKit
//
//  분석 SDK 를 넣지 않는다. **이벤트 규약과 발화 지점만** 공용화하고, 실제 전송은
//  앱이 주입한 싱크가 담당한다. 이렇게 하면 앱마다 이벤트 이름이 제각각이 되는 문제를
//  막으면서도 LeeoKit 이 특정 벤더에 묶이지 않는다.
//
//  - 기본값은 `LeeoNoopAnalytics` — 아무것도 하지 않는다 (분석 미도입 앱도 그대로 동작).
//  - `LeeoConsoleAnalytics` — DEBUG 에서 콘솔로 확인.
//  - `LeeoUsageAnalytics` — 이미 있는 `LeeoUsageReporter`(CloudKit)로 흘려보낸다.
//
//  LeeoKit 내부 컴포넌트(페이월·게이트·리뷰·피드백)는 스스로 이벤트를 발화하므로,
//  싱크만 꽂으면 "페이월 노출 → 구매 전환" 퍼널이 앱 코드 한 줄 없이 생긴다.
//
//  사용 예:
//      enum MyAppSpec: LeeoAppSpec {
//          ...
//          static let analytics: any LeeoAnalytics = LeeoUsageAnalytics(spec: MyAppSpec.self)
//      }
//

import Foundation

// MARK: - 이벤트

/// LeeoKit 이 발화하는 표준 이벤트. 앱 고유 이벤트는 `.custom` 을 쓴다.
public enum LeeoEvent: Sendable, Equatable {
    /// 게이트에 막혀 페이월을 띄워야 하는 상황이 발생 (key = 기능 키).
    case gateBlocked(key: String)
    /// 페이월 화면 노출 (reason = 유입 계기).
    case paywallShown(reason: String?)
    /// 페이월에서 상품 구매 시도.
    case purchaseStarted(productID: String)
    /// 구매 성공 (권한 확보).
    case purchaseCompleted(productID: String)
    /// 구매 실패/취소.
    case purchaseFailed(productID: String, reason: String?)
    /// 구매 복원 완료 (restored = 권한을 되찾았는지).
    case purchaseRestored(restored: Bool)
    /// 만족도 프롬프트 노출.
    case satisfactionPromptShown
    /// 리뷰 요청으로 이어짐.
    case reviewRequested
    /// 피드백 제출.
    case feedbackSubmitted(type: String)
    /// 앱 고유 이벤트.
    case custom(name: String, parameters: [String: String])

    /// 전송용 이벤트 이름 (snake_case 고정 — 벤더 간 이식성).
    public var name: String {
        switch self {
        case .gateBlocked:             return "gate_blocked"
        case .paywallShown:            return "paywall_shown"
        case .purchaseStarted:         return "purchase_started"
        case .purchaseCompleted:       return "purchase_completed"
        case .purchaseFailed:          return "purchase_failed"
        case .purchaseRestored:        return "purchase_restored"
        case .satisfactionPromptShown: return "satisfaction_prompt_shown"
        case .reviewRequested:         return "review_requested"
        case .feedbackSubmitted:       return "feedback_submitted"
        case .custom(let name, _):     return name
        }
    }

    /// 사용 통계(CloudKit)로 보낼 이름. 그 통계는 이름 한 칸만 싣기 때문에, 갈래가 곧 답인
    /// 이벤트는 `이름:갈래` 로 보낸다 — 허브는 앞부분으로 묶어 세고 갈래는 따로 보여 준다
    /// (`launch_incomplete:<name>` 과 같은 약속). 결제 실패는 이유가 없으면 사용자가 취소한 것인지
    /// 진짜 오류인지 가를 수 없다.
    public var usageName: String {
        switch self {
        case .purchaseFailed(_, let reason?) where !reason.isEmpty: return "\(name):\(reason)"
        // 페이월이 무엇 때문에 떴나 — 계기를 모르면 "보고도 안 산다" 를 어디서 고칠지 가를 수 없다.
        case .paywallShown(let reason?) where !reason.isEmpty: return "\(name):\(reason)"
        default: return name
        }
    }

    /// 전송용 파라미터.
    public var parameters: [String: String] {
        switch self {
        case .gateBlocked(let key):                    return ["key": key]
        case .paywallShown(let reason):                return reason.map { ["reason": $0] } ?? [:]
        case .purchaseStarted(let id),
             .purchaseCompleted(let id):               return ["product_id": id]
        case .purchaseFailed(let id, let reason):
            var p = ["product_id": id]
            if let reason { p["reason"] = reason }
            return p
        case .purchaseRestored(let restored):          return ["restored": restored ? "1" : "0"]
        case .satisfactionPromptShown, .reviewRequested: return [:]
        case .feedbackSubmitted(let type):             return ["type": type]
        case .custom(_, let parameters):               return parameters
        }
    }
}

// MARK: - 싱크

/// 이벤트를 어디로 보낼지 결정하는 최소 규약. 앱이 원하는 SDK 로 구현한다.
public protocol LeeoAnalytics: Sendable {
    func track(_ event: LeeoEvent)
}

public extension LeeoAnalytics {
    /// 앱 고유 이벤트 축약형.
    func track(_ name: String, _ parameters: [String: String] = [:]) {
        track(.custom(name: name, parameters: parameters))
    }
}

/// 기본값 — 아무것도 하지 않는다.
public struct LeeoNoopAnalytics: LeeoAnalytics {
    public init() {}
    public func track(_ event: LeeoEvent) {}
}

/// DEBUG 콘솔 출력용.
public struct LeeoConsoleAnalytics: LeeoAnalytics {
    public init() {}
    public func track(_ event: LeeoEvent) {
        #if DEBUG
        let params = event.parameters.isEmpty
            ? ""
            : " " + event.parameters.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: " ")
        print("📊 [Leeo] \(event.name)\(params)")
        #endif
    }
}

/// 이미 있는 CloudKit 사용 통계(`LeeoUsageReporter`)로 이벤트를 흘려보낸다.
/// 별도 SDK 없이 "분석 있음"을 만족시키는 가장 싼 경로.
public struct LeeoUsageAnalytics: LeeoAnalytics {
    private let reporter: LeeoUsageReporter

    public init(reporter: LeeoUsageReporter) {
        self.reporter = reporter
    }

    public init<Spec: LeeoAppSpec>(spec: Spec.Type) {
        self.init(reporter: LeeoUsageReporter(spec: spec))
    }

    public func track(_ event: LeeoEvent) {
        reporter.logEventInBackground(event.usageName)
    }
}

// MARK: - 핵심 행동

public extension LeeoEvent {
    /// 이 앱이 해 주는 일을 사용자가 실제로 한 순간 — 장표스냅의 촬영, 인생맛집의 식당 저장.
    ///
    /// 허브는 이것으로 "새로 온 사람이 첫날 핵심 기능까지 갔나" 를 센다. 화면을 연 것 · 결제 화면 ·
    /// 온보딩을 본 것은 핵심 행동이 아니다. 앱마다 하나나 둘, 그 앱을 깐 이유가 되는 행동에만 단다.
    /// 같은 행동은 하루 한 번만 나가니(`LeeoUsageReporter.coreActionPrefix`) 자주 불러도 된다.
    ///
    /// 열거형에 새 경우를 더하지 않고 `.custom` 으로 만든다 — `LeeoEvent` 를 빠짐없이 switch 하는
    /// 앱(욕망의 무지개 `UsageAnalytics`)이 LeeoKit 을 올리다 깨지지 않게.
    static func coreAction(_ action: String) -> LeeoEvent {
        .custom(name: LeeoUsageReporter.coreActionPrefix + action, parameters: ["action": action])
    }
}

// MARK: - 전역 접근점

/// LeeoKit 내부 컴포넌트가 이벤트를 발화할 때 쓰는 창구.
///
/// 뷰/스토어에 Spec 타입이 항상 흘러가 있지는 않으므로, 앱 시작 시 한 번 등록해두고
/// 내부에서는 여기로 보낸다. 등록하지 않으면 no-op 이라 아무 일도 일어나지 않는다.
public enum LeeoAnalyticsCenter {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var sink: any LeeoAnalytics = LeeoNoopAnalytics()

    /// 앱 시작 시 1회. 보통 `LeeoAnalyticsCenter.register(MyAppSpec.self)` 로 충분하다.
    public static func register(_ sink: any LeeoAnalytics) {
        lock.lock(); defer { lock.unlock() }
        self.sink = sink
    }

    /// 계약에 선언된 싱크를 그대로 등록한다.
    public static func register<Spec: LeeoAppSpec>(_ spec: Spec.Type) {
        register(spec.analytics)
    }

    /// 이벤트 발화 — LeeoKit 내부와 앱 양쪽에서 쓸 수 있다.
    public static func track(_ event: LeeoEvent) {
        lock.lock()
        let current = sink
        lock.unlock()
        // 핵심 행동은 기기 안에서도 센다 — 서버로는 하루 한 번이지만 "오래 쓴 사람" 은 횟수로 가린다.
        if event.name.hasPrefix(LeeoUsageReporter.coreActionPrefix) {
            LeeoEngagement.shared.registerCoreAction()
        }
        current.track(event)
    }
}
