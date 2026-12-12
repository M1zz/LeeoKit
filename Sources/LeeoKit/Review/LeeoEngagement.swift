//
//  LeeoEngagement.swift
//  LeeoKit
//
//  앱 사용 신호(실행 횟수·설치 후 경과일·의미 있는 행동 수)를 기록해
//  리뷰 요청/만족도 프롬프트의 타이밍을 판단한다. UserDefaults 기반이라 의존성 0.
//  앱 그룹 공유가 필요하면 suiteName 을 지정한다.
//
//  사용 예:
//      // 앱 시작 시 1회
//      LeeoEngagement.shared.registerLaunch()
//      // 저장/완료/공유 등 긍정적 행동 후
//      LeeoEngagement.shared.registerSignificantEvent()
//

import Foundation

public final class LeeoEngagement: @unchecked Sendable {
    /// 표준 UserDefaults 를 쓰는 공용 인스턴스.
    public static let shared = LeeoEngagement()

    private let defaults: UserDefaults
    private let prefix = "leeo.engagement."

    /// - Parameter suiteName: 앱 그룹 등 공유 저장소를 쓰려면 지정 (없으면 .standard)
    public init(suiteName: String? = nil) {
        self.defaults = suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    private func key(_ k: String) -> String { prefix + k }

    // MARK: - 읽기

    /// 설치(최초 실행) 시각 — 처음 접근할 때 고정된다.
    public var installDate: Date {
        if let t = defaults.object(forKey: key("installDate")) as? Date { return t }
        let now = Date()
        defaults.set(now, forKey: key("installDate"))
        return now
    }

    public var daysSinceInstall: Int {
        Calendar.current.dateComponents([.day], from: installDate, to: Date()).day ?? 0
    }

    /// 앱을 실행한 누적 횟수.
    public var launchCount: Int { defaults.integer(forKey: key("launchCount")) }

    /// 의미 있는 긍정 행동(저장/완료/공유 등)의 누적 횟수.
    public var significantEventCount: Int { defaults.integer(forKey: key("eventCount")) }

    // MARK: - 기록

    /// 앱 시작 시 1회 호출. 갱신된 실행 횟수를 반환한다.
    @discardableResult
    public func registerLaunch() -> Int {
        _ = installDate   // 설치 시각 고정 보장
        let n = launchCount + 1
        defaults.set(n, forKey: key("launchCount"))
        return n
    }

    /// 사용자가 만족했을 법한 긍정 행동 뒤에 호출. 갱신된 이벤트 수를 반환한다.
    /// 그 순간을 `significantEventNotification` 으로도 알린다 — 함께 쓰기 좋은 앱 카드(`LeeoCrossPromo`)가 이 순간을 기다린다.
    @discardableResult
    public func registerSignificantEvent() -> Int {
        let n = significantEventCount + 1
        defaults.set(n, forKey: key("eventCount"))
        NotificationCenter.default.post(name: Self.significantEventNotification, object: self)
        return n
    }

    /// 긍정 행동이 막 기록됐다. 부른 스레드에서 온다.
    public static let significantEventNotification = Notification.Name("LeeoEngagement.significantEvent")

    /// 핵심 행동(`LeeoEvent.coreAction`)을 한 누적 횟수. 서버로는 하루 한 번만 나가지만 여기는 할 때마다 센다.
    public var coreActionCount: Int { defaults.integer(forKey: key("coreActionCount")) }

    /// `LeeoAnalyticsCenter` 가 핵심 행동을 보낼 때 부른다. 앱이 따로 부를 일은 없다.
    @discardableResult
    public func registerCoreAction() -> Int {
        let n = coreActionCount + 1
        defaults.set(n, forKey: key("coreActionCount"))
        NotificationCenter.default.post(name: Self.coreActionNotification, object: self)
        return n
    }

    /// 핵심 행동이 막 기록됐다 — 인터뷰 설문(`LeeoInterview`)이 이 순간을 기다린다. 부른 스레드에서 온다.
    public static let coreActionNotification = Notification.Name("LeeoEngagement.coreAction")

    // MARK: - 프롬프트 쿨다운/버전 기록 (LeeoReviewRequest 가 사용)

    func lastPromptDate(_ id: String) -> Date? { defaults.object(forKey: key("lastPrompt.\(id)")) as? Date }
    func markPrompted(_ id: String) { defaults.set(Date(), forKey: key("lastPrompt.\(id)")) }
    func lastPromptedVersion(_ id: String) -> String? { defaults.string(forKey: key("lastVersion.\(id)")) }
    func markPromptedVersion(_ id: String, _ version: String) { defaults.set(version, forKey: key("lastVersion.\(id)")) }
    func clearPrompted(_ id: String) {
        defaults.removeObject(forKey: key("lastPrompt.\(id)"))
        defaults.removeObject(forKey: key("lastVersion.\(id)"))
    }

    // "나중에" — 미룬 시각과 그때의 긍정 행동 수 (새로 해낸 일이 있어야 다시 묻는다)
    func lastLaterDate(_ id: String) -> Date? { defaults.object(forKey: key("lastLater.\(id)")) as? Date }
    func eventsAtLater(_ id: String) -> Int { defaults.integer(forKey: key("eventsAtLater.\(id)")) }
    func markLater(_ id: String) {
        defaults.set(Date(), forKey: key("lastLater.\(id)"))
        defaults.set(significantEventCount, forKey: key("eventsAtLater.\(id)"))
    }
    func laterCount(_ id: String, version: String) -> Int { defaults.integer(forKey: key("laterCount.\(id).\(version)")) }
    func setLaterCount(_ id: String, version: String, _ n: Int) { defaults.set(n, forKey: key("laterCount.\(id).\(version)")) }

    // 한 문장 의견 기록 (LeeoVoice 가 사용) — 같은 저장소 · 같은 접두어라 reset() 이 함께 지운다.
    func voiceValue(_ k: String) -> Any? { defaults.object(forKey: key("voice.\(k)")) }
    func setVoiceValue(_ v: Any?, _ k: String) { defaults.set(v, forKey: key("voice.\(k)")) }

    // 인터뷰 설문 기록 (LeeoInterview 가 사용) — 같은 저장소 · 같은 접두어라 reset() 이 함께 지운다.
    func interviewValue(_ k: String) -> Any? { defaults.object(forKey: key("interview.\(k)")) }
    func setInterviewValue(_ v: Any?, _ k: String) { defaults.set(v, forKey: key("interview.\(k)")) }

    /// 테스트/디버그용 — 모든 기록 초기화.
    public func reset() {
        for k in defaults.dictionaryRepresentation().keys where k.hasPrefix(prefix) {
            defaults.removeObject(forKey: k)
        }
    }
}
