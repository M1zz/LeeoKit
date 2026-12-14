//
//  LeeoBeta.swift
//  LeeoKit
//
//  베타 테스터 모집 — 앱 안에서 TestFlight 공개 링크로 테스터를 받는다.
//
//  운영 규칙(https://m1zz.github.io/portfolio-github-pages/beta/):
//    · 테스터는 2주 배포 주기마다 과제 1개를 해 보고 TestFlight 스크린샷 피드백으로 알린다.
//    · 테스트 빌드(TestFlight)에서는 인앱 구매가 샌드박스라 모든 유료 기능이 무료 — 따로 열어 주지 않는다.
//    · 6주기를 함께하면 App Store 버전 1개월 이용권(월 구독 1개월 무료 오퍼 코드)으로 졸업. 평생은 주지 않는다.
//    · App Store 리뷰 · 별점은 조건에도 보상에도 넣지 않는다(가이드라인).
//
//  앱은 계약에 링크 하나만 적으면 설정의 지원 칸(`LeeoSupportSection`)에 줄이 저절로 선다:
//
//      static let beta: LeeoBetaConfig? = LeeoBetaConfig(
//          testFlightURL: URL(string: "https://testflight.apple.com/join/XXXXXXXX")!)
//
//  모집은 아무에게나 하지 않는다 — 의견을 보낸 적이 있거나 자주 여는 사람에게만(`LeeoBeta.invites`).
//  TestFlight 빌드에서는 모집 대신 "베타 테스터" 배지와 과제 · 보고 방법 안내가 선다.
//

import Foundation
#if canImport(StoreKit)
import StoreKit
#endif

/// 앱마다 다른 것 — TestFlight 공개 링크와 규칙 페이지.
public struct LeeoBetaConfig: Sendable, Equatable {
    /// TestFlight 공개 링크(App Store Connect → TestFlight → 외부 그룹 → 공개 링크).
    public var testFlightURL: URL
    /// 운영 규칙 페이지. 모든 앱이 같은 규칙을 쓴다.
    public var rulesURL: URL
    /// 자주 여는 사람으로 치는 실행 횟수 — 의견을 보낸 적이 없어도 이만큼 열었으면 모집 줄을 보인다.
    public var minimumLaunches: Int

    public init(testFlightURL: URL,
                rulesURL: URL = LeeoBeta.defaultRulesURL,
                minimumLaunches: Int = 10) {
        self.testFlightURL = testFlightURL
        self.rulesURL = rulesURL
        self.minimumLaunches = minimumLaunches
    }
}

public enum LeeoBeta {
    public static let defaultRulesURL = URL(string: "https://m1zz.github.io/portfolio-github-pages/beta/")!

    /// 졸업까지의 주기 수 — 규칙 페이지와 같아야 한다.
    public static let graduationCycles = 6

    /// 모집 줄을 보일까. 순수 함수 — 시험한다.
    ///  - 링크가 없거나 이미 테스트 빌드면 안 보인다.
    ///  - "다음에 할게요" 를 눌렀으면 안 보인다.
    ///  - 이미 참여한 사람(의견을 보냈거나 자주 연 사람)에게만.
    public static func invites(config: LeeoBetaConfig?, isBetaBuild: Bool, dismissed: Bool,
                               hasSentFeedback: Bool, launchCount: Int) -> Bool {
        guard let config, !isBetaBuild, !dismissed else { return false }
        return hasSentFeedback || launchCount >= config.minimumLaunches
    }

    // MARK: 테스트 빌드인가

    /// 이 실행이 TestFlight 빌드인가. 앱 전체에서 한 번만 묻는다.
    /// Xcode 로 돌린 개발 빌드는 `xcode` 라서 테스트 빌드로 치지 않는다.
    public static func isBetaBuild() async -> Bool {
        if let cached = cache.value { return cached }
        let value = isSandbox(await environment())
        cache.value = value
        return value
    }

    /// 이미 물어본 답 — 아직이면 nil. 화면이 처음 그릴 때 읽는다(`bootstrap` 이 미리 묻는다).
    public static var knownBetaBuild: Bool? { cache.value }

    static func isSandbox(_ environment: String) -> Bool {
        environment.lowercased() == "sandbox"
    }

    private static func environment() async -> String {
        #if canImport(StoreKit)
        if let result = try? await AppTransaction.shared {
            switch result {
            case .verified(let app), .unverified(let app, _): return app.environment.rawValue
            }
        }
        #endif
        return "Production"
    }

    private final class Cache: @unchecked Sendable { var value: Bool? }
    private static let cache = Cache()

    // MARK: 제안 모달 (`LeeoBetaInviteHost`)

    /// `bootstrap` 이 계약에서 적어 둔다 — 화면 쪽 호스트는 계약 타입을 모른다.
    struct Registration: @unchecked Sendable {
        let config: LeeoBetaConfig
        let hasSentFeedback: () -> Bool
    }
    nonisolated(unsafe) static var registration: Registration?

    static func register<Spec: LeeoAppSpec>(_ spec: Spec.Type) {
        guard let config = Spec.beta else { registration = nil; return }
        registration = Registration(config: config,
                                    hasSentFeedback: { !LeeoFeedbackService(spec: Spec.self).sentFeedback.isEmpty })
    }

    /// 제안 모달은 한 번만 — 닫아도 설정의 모집 줄은 남는다.
    static let offeredKey = "leeo.beta.inviteOffered"

    // MARK: 모집을 접었는가

    static let dismissedKey = "leeo.beta.inviteDismissed"

    public static var isInviteDismissed: Bool {
        get { UserDefaults.standard.bool(forKey: dismissedKey) }
        set { UserDefaults.standard.set(newValue, forKey: dismissedKey) }
    }
}
