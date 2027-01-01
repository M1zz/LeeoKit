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
//  설정의 줄은 누구에게나 보인다(`LeeoBeta.showsRow`). 앱이 먼저 꺼내는 제안 카드는 의견이 채택된 사람,
//  의견을 보낸 사람, 자주 여는 사람에게만 한 번(`LeeoBeta.audience`).
//  제안 카드는 웹 페이지를 띄우지 않는다. 앱 카드로 짧게 말하고, 더 읽고 싶은 사람만 Safari 로 이야기 페이지를 연다.
//  테스터가 넉넉히 모이면 `RemoteFlags` 레코드의 `betaRecruiting` 을 0 으로 해서 심사 없이 모집을 멈춘다.
//  TestFlight 빌드에서는 모집 대신 "베타 테스터" 배지와 과제 · 보고 방법 안내가 선다.
//

import Foundation
import CloudKit
#if canImport(StoreKit)
import StoreKit
#endif

/// 앱마다 다른 것 — TestFlight 공개 링크와 규칙 페이지.
public struct LeeoBetaConfig: Sendable, Equatable {
    /// TestFlight 공개 링크(App Store Connect → TestFlight → 외부 그룹 → 공개 링크).
    public var testFlightURL: URL
    /// 운영 규칙 페이지. 모든 앱이 같은 규칙을 쓴다.
    public var rulesURL: URL
    /// 자주 여는 사람으로 치는 실행 횟수 — 의견을 보낸 적이 없어도 이만큼 열었으면 제안 카드를 보인다.
    public var minimumLaunches: Int
    /// 이 앱에서 늘 써 보면 좋은 것 — 버전과 상관없는 핵심 흐름. 앱의 String Catalog 로 번역한 글.
    /// 예: "키보드에서 단축어를 눌러 바로 넣어 보기", "다른 앱에서 복사한 글이 기록에 들어오는지".
    public var everyday: [String]
    /// 이번 업데이트에서 특히 볼 것. 적은 버전의 빌드에서만 보인다 — 다음 빌드에서 고치는 것을
    /// 잊어도 지난 과제가 남아 있지 않게.
    public var focus: LeeoBetaFocus?

    public init(testFlightURL: URL,
                rulesURL: URL = LeeoBeta.defaultRulesURL,
                minimumLaunches: Int = 10,
                everyday: [String] = [],
                focus: LeeoBetaFocus? = nil) {
        self.testFlightURL = testFlightURL
        self.rulesURL = rulesURL
        self.minimumLaunches = minimumLaunches
        self.everyday = everyday
        self.focus = focus
    }
}

/// 이번 업데이트에서 특히 볼 것 — 그 버전(CFBundleShortVersionString)에서만.
public struct LeeoBetaFocus: Sendable, Equatable {
    public var version: String
    public var items: [String]

    public init(version: String, items: [String]) {
        self.version = version
        self.items = items
    }
}

/// 제안을 받는 사람 — 첫 문장이 달라진다.
public enum LeeoBetaAudience: Equatable, Sendable {
    /// 보낸 의견이 채택된 사람.
    case adopted
    /// 의견을 보낸 적이 있는 사람.
    case sentFeedback
    /// 의견은 없어도 자주 여는 사람.
    case frequent
}

public enum LeeoBeta {
    public static let defaultRulesURL = URL(string: "https://m1zz.github.io/portfolio-github-pages/beta/")!

    /// 졸업까지의 주기 수 — 규칙 페이지와 같아야 한다.
    public static let graduationCycles = 6

    /// 설정의 모집 줄을 보일까. 순수 함수 — 시험한다.
    /// 스스로 찾아온 사람이라 연 횟수를 따지지 않고, 제안을 미룬 사람에게도 길을 남긴다.
    public static func showsRow(config: LeeoBetaConfig?, isBetaBuild: Bool, recruiting: Bool) -> Bool {
        config != nil && !isBetaBuild && recruiting
    }

    /// 먼저 제안할까. 순수 함수 — 시험한다.
    ///  - 링크가 없거나 이미 테스트 빌드면 안 보인다.
    ///  - "다음에 할게요" 를 눌렀으면 안 보인다.
    ///  - 이미 참여한 사람(의견을 보냈거나 자주 연 사람)에게만.
    public static func invites(config: LeeoBetaConfig?, isBetaBuild: Bool, dismissed: Bool,
                               hasSentFeedback: Bool, launchCount: Int) -> Bool {
        audience(config: config, isBetaBuild: isBetaBuild, dismissed: dismissed, recruiting: true,
                 hasAdoptedFeedback: false, hasSentFeedback: hasSentFeedback, launchCount: launchCount) != nil
    }

    /// 누구에게 어떤 말로 제안할까. nil 이면 제안하지 않는다. 순수 함수 — 시험한다.
    ///  - 모집을 멈췄으면(`recruiting` 끔, 허브 · CloudKit `RemoteFlags` 의 `betaRecruiting` = 0) 아무에게도.
    ///  - 의견이 채택된 사람 → 의견을 보낸 사람 → 자주 연 사람 순으로 첫 문장이 달라진다.
    public static func audience(config: LeeoBetaConfig?, isBetaBuild: Bool, dismissed: Bool, recruiting: Bool,
                                hasAdoptedFeedback: Bool, hasSentFeedback: Bool, launchCount: Int) -> LeeoBetaAudience? {
        guard let config, !isBetaBuild, !dismissed, recruiting else { return nil }
        if hasAdoptedFeedback { return .adopted }
        if hasSentFeedback { return .sentFeedback }
        if launchCount >= config.minimumLaunches { return .frequent }
        return nil
    }

    /// 이야기 페이지(규칙 페이지) — 앱의 언어로 연다. 페이지가 모르는 언어면 페이지가 기기 언어로 고른다.
    public static func storyURL(_ config: LeeoBetaConfig, language: String? = Bundle.main.preferredLocalizations.first) -> URL {
        guard let language, !language.isEmpty,
              var components = URLComponents(url: config.rulesURL, resolvingAgainstBaseURL: false) else { return config.rulesURL }
        components.queryItems = (components.queryItems ?? []).filter { $0.name != "lang" } + [URLQueryItem(name: "lang", value: language)]
        return components.url ?? config.rulesURL
    }

    /// 지금 버전에서 보일 "이번 업데이트에서 특히" 목록. 버전이 다르거나 비었으면 nil —
    /// 그때는 TestFlight 앱의 "테스트할 내용" 을 가리킨다. 순수 함수 — 시험한다.
    public static func currentFocus(_ config: LeeoBetaConfig,
                                    appVersion: String? = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) -> [String]? {
        guard let focus = config.focus, focus.version == appVersion, !focus.items.isEmpty else { return nil }
        return focus.items
    }

    // MARK: 모집 중인가 (원격)

    /// 테스터가 넉넉히 모이면 심사 없이 모집을 멈춘다 — 앱의 `RemoteFlags` 레코드(`flags_<appId>`)에
    /// Int64 필드 `betaRecruiting` 을 0 으로. 필드나 레코드가 없으면 모집 중(켬)이다.
    static let recruitingField = "betaRecruiting"
    static let recruitingCacheKey = "leeo.beta.recruiting"

    /// 마지막으로 알던 값. 한 번도 못 받았으면 켬.
    public static var isRecruiting: Bool {
        UserDefaults.standard.object(forKey: recruitingCacheKey) as? Bool ?? true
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
        let sentFeedback: () -> [LeeoSentFeedback]
        /// 모집 중인지 서버에 묻는다. 못 물으면 마지막으로 알던 값.
        let refreshRecruiting: () async -> Bool
        /// 앱이 계약에 적은 분석 싱크로 보낸다 — 앱 안의 통계 끄기를 따르게. 싱크가 없는 앱은
        /// 조용히 버려지지 않게 사용 통계(`LeeoUsageReporter`)로 바로 보낸다.
        let log: (String) -> Void
    }
    nonisolated(unsafe) static var registration: Registration?

    /// 모집을 켠다 — 제안 카드 · 지원 기록이 이 뒤로 돈다. `LeeoKit.bootstrap` 이 부르므로,
    /// **bootstrap 을 쓰지 않는 앱만** 앱 시작 때 한 번 직접 부른다(빠뜨리면 카드가 안 뜨고 기록도 없다).
    public static func start<Spec: LeeoAppSpec>(_ spec: Spec.Type, checksBuild: Bool = true) {
        register(spec)
        // 테스트 빌드인지 미리 물어 둔다 — 설정의 모집 · 테스터 줄이 처음 그릴 때 바로 읽는다.
        if Spec.beta != nil, checksBuild { Task { _ = await isBetaBuild() } }
    }

    static func register<Spec: LeeoAppSpec>(_ spec: Spec.Type) {
        guard let config = Spec.beta else { registration = nil; return }
        registration = Registration(config: config,
                                    sentFeedback: { LeeoFeedbackService(spec: Spec.self).sentFeedback },
                                    refreshRecruiting: { await fetchRecruiting(Spec.feedback) },
                                    log: { log($0, spec: spec) })
    }

    private static func log<Spec: LeeoAppSpec>(_ name: String, spec: Spec.Type) {
        if Spec.analytics is LeeoNoopAnalytics {
            LeeoUsageReporter(spec: spec).logEventInBackground(name)
        } else {
            Spec.analytics.track(.custom(name: name, parameters: [:]))
        }
    }

    /// 앱 `RemoteFlags` 레코드의 `betaRecruiting` 하나만 읽는다. 앱 플래그 갱신의 간격 기록은 건드리지 않는다.
    private static func fetchRecruiting(_ feedback: LeeoFeedbackConfig) async -> Bool {
        let database = CKContainer(identifier: feedback.containerIdentifier).publicCloudDatabase
        let recordName = "flags_\(feedback.appIdentifier ?? "default")"
        do {
            let record = try await database.record(for: CKRecord.ID(recordName: recordName))
            let value = (record[recruitingField] as? Int64).map { $0 != 0 } ?? true
            UserDefaults.standard.set(value, forKey: recruitingCacheKey)
            return value
        } catch let error as CKError where error.code == .unknownItem {
            UserDefaults.standard.set(true, forKey: recruitingCacheKey)
            return true
        } catch {
            return isRecruiting
        }
    }

    /// 제안 모달은 한 번만 — 닫아도 설정의 모집 줄은 남는다.
    static let offeredKey = "leeo.beta.inviteOffered"
    /// 입장권을 건넸나 — 한 번만.
    static let welcomedKey = "leeo.beta.welcomed"

    // MARK: 지원 기록

    /// 허브 '베타 테스터' 칸이 "제안을 본 사람 → 지원한 사람" 으로 센다. 이름을 바꾸면 허브 숫자가 끊긴다.
    static let shownEvent = "beta_invite_shown"
    static let joinEvent = "beta_join"

    /// 제안 카드나 모집 화면을 보였다.
    static func trackShown() { registration?.log(shownEvent) }
    /// 참여 단추를 눌러 TestFlight 링크를 열었다. 실제로 들어왔는지는 TestFlight 만 안다.
    static func trackJoin() { registration?.log(joinEvent) }

    // MARK: 모집을 접었는가

    static let dismissedKey = "leeo.beta.inviteDismissed"

    public static var isInviteDismissed: Bool {
        get { UserDefaults.standard.bool(forKey: dismissedKey) }
        set { UserDefaults.standard.set(newValue, forKey: dismissedKey) }
    }
}
