//
//  LeeoInterview.swift
//  LeeoKit
//
//  오래 쓴 사람에게 딱 한 번, 짧게 묻고 인터뷰를 청한다.
//
//  허브의 숫자는 "몇 명이 남았나" 를 말하지만 "왜 남았나" 는 말하지 않는다. 그건 오래 쓴 사람에게
//  직접 물어야 안다. 그래서 핵심 행동을 막 끝낸 순간, 두 가지만 묻고(어떻게 알게 됐는지 · 어디에
//  쓰는지) 끝에 15분 이야기를 청한다. 좋다고 한 사람만 연락처를 남긴다.
//
//  누구에게: 처음 쓴 지 7일이 지났고 핵심 행동을 3번 이상 한 사람(`LeeoInterviewPolicy`).
//            핵심 행동을 보내지 않는 앱이면 5번 이상 켠 사람. 판단은 기기 안에서만 한다.
//  언제: 핵심 행동(`LeeoEvent.coreAction`) 직후, 설치마다 한 번. 닫아도 다시 묻지 않는다(버전이 바뀌어도).
//  어디로: 피드백과 같은 허브(`LeeoFeedbackService`). `type` 이 연락처가 있으면 `interview`,
//          없으면 `survey`. 새 필드를 쓰지 않는다 — 연락처는 원래 있던 `contactEmail` 칸에.
//
//  앱이 할 일: 루트 화면에 `.leeoInterviewSurvey(Spec.self)` 한 줄. 끄거나 문구를 바꾸려면 Spec 의 `interview`.
//  확인: 실행 환경변수 `LEEO_INTERVIEW_FORCE=1` 이면 조건 없이 켤 때 바로 뜬다.
//

import Foundation

// MARK: - 앱마다 바꿀 것

public struct LeeoInterviewConfig: Sendable {
    /// false 면 묻지 않는다.
    public var isEnabled: Bool
    /// "어떤 일에 쓰세요?" 대신 물을 말. nil 이면 기본 문구.
    public var useQuestion: String?
    /// 그 질문에 먼저 누를 보기 3~5개. 비어 있으면 글로만 받는다. 앱이 제 쓰임새를 앱의 번역으로 적는다.
    public var useChoices: [LeeoChoice]
    /// "15분 이야기 나눠 주실 수 있나요?" 대신 청할 말. nil 이면 기본 문구.
    public var invite: String?
    /// 인터뷰 보상 안내 — 이 앱 1개월 이용권(월 구독 1개월 무료 코드), 이미 평생을 가졌으면 개발자의 다른 앱 1개월.
    /// 보상은 평생을 주지 않는다(2026-12-14). 팔 것이 없는 무료 앱은 false (이용권이 뜻이 없다). 보상은 인터뷰 뒤 개발자가 직접 보낸다.
    public var offersReward: Bool

    public init(isEnabled: Bool = true, useQuestion: String? = nil, useChoices: [LeeoChoice] = [],
                invite: String? = nil, offersReward: Bool = true) {
        self.isEnabled = isEnabled
        self.useQuestion = useQuestion
        self.useChoices = useChoices
        self.invite = invite
        self.offersReward = offersReward
    }

    public static let off = LeeoInterviewConfig(isEnabled: false)
}

// MARK: - 알게 된 곳

/// rawValue 는 허브가 `알게 된 곳:` 줄로 읽는다 — 바꾸지 않는다.
public enum LeeoInterviewSource: String, CaseIterable, Identifiable, Sendable {
    case appStoreSearch, appStoreFeatured, friend, social, web, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .appStoreSearch:   return L("App Store 검색", comment: "Interview source: App Store search")
        case .appStoreFeatured: return L("App Store 추천", comment: "Interview source: featured on the App Store")
        case .friend:           return L("친구 · 지인", comment: "Interview source: friend or acquaintance")
        case .social:           return L("SNS", comment: "Interview source: social media")
        case .web:              return L("웹 · 블로그", comment: "Interview source: web or blog")
        case .other:            return L("기타", comment: "Feedback type: other")
        }
    }
}

/// 인터뷰 연락 방법. 메신저 ID 만으로는 어디로 연락할지 모르므로 고르게 한다.
public enum LeeoInterviewChannel: String, CaseIterable, Identifiable, Sendable {
    case email, kakao, line, whatsapp, telegram, wechat, other

    public var id: String { rawValue }

    /// 메신저 이름은 고유명사라 번역하지 않는다.
    public var title: String {
        switch self {
        case .email:    return L("이메일", comment: "Feedback contact: email")
        case .kakao:    return "KakaoTalk"
        case .line:     return "LINE"
        case .whatsapp: return "WhatsApp"
        case .telegram: return "Telegram"
        case .wechat:   return "WeChat"
        case .other:    return L("기타", comment: "Feedback type: other")
        }
    }

    var placeholder: String {
        switch self {
        case .email: return "name@example.com"
        case .other: return L("이메일 또는 메신저 ID", comment: "Interview: contact field placeholder (email or messenger ID)")
        default:     return "\(title) ID"
        }
    }

    /// 그 나라에서 많이 쓰는 메신저를 앞에. 이메일은 늘 맨 앞, 기타는 맨 뒤.
    static func ordered(region: String?) -> [LeeoInterviewChannel] {
        let first: [LeeoInterviewChannel]
        switch region {
        case "KR":             first = [.kakao]
        case "JP", "TW", "TH": first = [.line]
        case "CN":             first = [.wechat]
        case "RU", "UA", "IR": first = [.telegram]
        default:               first = []
        }
        let rest: [LeeoInterviewChannel] = [.whatsapp, .telegram, .line, .kakao, .wechat].filter { !first.contains($0) }
        return [.email] + first + rest + [.other]
    }

    /// 허브가 읽는 연락처 — 이메일은 그대로, 메신저는 "WhatsApp: id".
    func contact(_ value: String) -> String {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return "" }
        return self == .email || self == .other ? v : "\(title): \(v)"
    }
}

// MARK: - 누구에게

public struct LeeoInterviewPolicy: Sendable {
    /// 처음 쓴 날부터 이만큼 지나야 한다.
    public var minDaysSinceInstall: Int
    /// 핵심 행동을 이만큼 했거나,
    public var minCoreActions: Int
    /// 핵심 행동을 세지 않는 앱(한 번도 안 옴)이면 이만큼 켰거나.
    public var minLaunchesWithoutCoreAction: Int

    public init(minDaysSinceInstall: Int = 7, minCoreActions: Int = 3, minLaunchesWithoutCoreAction: Int = 5) {
        self.minDaysSinceInstall = minDaysSinceInstall
        self.minCoreActions = minCoreActions
        self.minLaunchesWithoutCoreAction = minLaunchesWithoutCoreAction
    }

    public static let `default` = LeeoInterviewPolicy()
}

public enum LeeoInterview {
    /// 디버그용 — 이 환경변수가 "1" 이면 조건 · 한 번만을 건너뛰고 켤 때 바로 띄운다.
    public static let forceEnvironmentKey = "LEEO_INTERVIEW_FORCE"

    public static var isForced: Bool { ProcessInfo.processInfo.environment[forceEnvironmentKey] == "1" }

    /// 지금 물을 때인가. 한 번 띄웠으면 다시는 false.
    public static func shouldAsk(config: LeeoInterviewConfig = LeeoInterviewConfig(),
                                 policy: LeeoInterviewPolicy = .default,
                                 engagement: LeeoEngagement = .shared,
                                 now: Date = Date(),
                                 forced: Bool = isForced) -> Bool {
        if forced { return true }
        guard config.isEnabled, engagement.interviewValue("asked") as? Bool != true else { return false }
        let days = Calendar.current.dateComponents([.day], from: engagement.installDate, to: now).day ?? 0
        guard days >= policy.minDaysSinceInstall else { return false }
        let actions = engagement.coreActionCount
        return actions >= policy.minCoreActions
            || (actions == 0 && engagement.launchCount >= policy.minLaunchesWithoutCoreAction)
    }

    /// 띄우는 순간 — 닫혀도 다시 묻지 않게 먼저 적는다.
    public static func markShown(engagement: LeeoEngagement = .shared) {
        engagement.setInterviewValue(true, "asked")
        LeeoAnalyticsCenter.track(.custom(name: "interview_shown", parameters: [:]))
    }

    /// 허브에 남길 종류. 연락처가 있어야 인터뷰 지원이다.
    static func recordType(contact: String) -> String {
        contact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "survey" : "interview"
    }

    /// 보낸 의견 목록에 보일 종류 이름. 이 화면이 보낸 것이 아니면 nil.
    static func typeName(_ raw: String) -> String? {
        switch raw {
        case "survey":    return L("설문", comment: "Feedback type: short survey answer")
        case "interview": return L("인터뷰 신청", comment: "Feedback type: signed up for an interview with the developer")
        default:          return nil
        }
    }

    /// 보낼 글 — 질문과 답을 빈 줄로 이어 피드백 양식(`LeeoFeedbackComposer`)과 같은 모양으로.
    static func message(source: LeeoInterviewSource?, use: String, useQuestion: String) -> String {
        var blocks: [String] = []
        if let source {
            blocks.append("\(L("어떻게 알게 되셨어요?", comment: "Interview question: how did you find this app"))\n\(source.title)")
        }
        let answer = use.trimmingCharacters(in: .whitespacesAndNewlines)
        if !answer.isEmpty { blocks.append("\(useQuestion)\n\(answer)") }
        return blocks.joined(separator: "\n\n")
    }

    /// 허브가 읽는 줄. 번역하지 않는다.
    static func contextLines(source: LeeoInterviewSource?, use: LeeoChoice? = nil, engagement: LeeoEngagement) -> [String] {
        var lines: [String] = []
        if let source { lines.append("알게 된 곳: \(source.rawValue)") }
        if let use { lines.append("고른 것: \(use.id)") }
        lines.append("설치: \(max(0, engagement.daysSinceInstall))일")
        lines.append("핵심 행동: \(engagement.coreActionCount)")
        lines.append("실행: \(engagement.launchCount)")
        return lines
    }
}

#if !os(watchOS)
import SwiftUI

// MARK: - 화면

struct LeeoInterviewSheet<Spec: LeeoAppSpec>: View {
    let engagement: LeeoEngagement

    @Environment(\.dismiss) private var dismiss
    @State private var source: LeeoInterviewSource?
    @State private var use = ""
    @State private var useChoice: LeeoChoice?
    @State private var wantsInterview = false
    @State private var contact = ""
    @State private var channel: LeeoInterviewChannel = .email
    private let channels = LeeoInterviewChannel.ordered(region: Locale.current.region?.identifier)
    @State private var sent = false
    @State private var submitted = false

    private var config: LeeoInterviewConfig { Spec.interview }
    private var useQuestion: String {
        config.useQuestion ?? L("어떤 일에 쓰세요?", comment: "Interview question: what do you use this app for")
    }
    private var trimmedContact: String { contact.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasAnswer: Bool {
        source != nil || useChoice != nil || !use.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !trimmedContact.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if sent {
                    Label(L("고마워요! 잘 전해졌어요.", comment: "Voice: sent thanks"), systemImage: "heart.fill")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("잠깐 여쭤봐도 될까요?", comment: "Interview: sheet title"))
                            .font(.title2.weight(.bold))
                        Text(L("오래 써 주셔서 고마워요. 1분이면 끝나요.", comment: "Interview: sheet subtitle — thanks for using the app a long time, takes a minute"))
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                    sourcePicker
                    useField
                    inviteCard
                    buttons
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        #if os(iOS) || os(visionOS)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        #else
        .frame(minWidth: 440, minHeight: 520)
        #endif
        .onAppear { LeeoInterview.markShown(engagement: engagement) }
        // 답한 게 있으면 "다음에" 로 닫아도 그만큼은 보낸다 — 다시 묻지 않으니 그 답이 전부다.
        .onDisappear { if hasAnswer { submit() } }
    }

    private var sourcePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("어떻게 알게 되셨어요?", comment: "Interview question: how did you find this app"))
                .font(.headline)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(LeeoInterviewSource.allCases) { option in
                    let isOn = source == option
                    Button {
                        source = isOn ? nil : option
                    } label: {
                        Text(option.title)
                            .font(.body.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            // 고르면 글자색 · 바탕색을 뒤집는다 (LeeoVoice 와 같은 말).
                            .foregroundStyle(isOn ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isOn ? Color.primary : Color.primary.opacity(0.06)))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .animation(.snappy(duration: 0.2), value: source)
        }
    }

    private var useField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(useQuestion)
                .font(.headline)
            if !config.useChoices.isEmpty { LeeoChoiceList(choices: config.useChoices, selection: $useChoice) }
            TextField(config.useChoices.isEmpty
                        ? L("한 문장이면 충분해요", comment: "Voice: answer placeholder")
                        : L("조금 더 알려 주세요 (선택)", comment: "Survey: optional free-text field under the choices — tell us a little more"),
                      text: $use, axis: .vertical)
                .lineLimit(1...3)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.primary.opacity(0.06)))
                .onChange(of: use) { _, new in
                    if new.count > LeeoVoice.maxLength { use = String(new.prefix(LeeoVoice.maxLength)) }
                }
        }
    }

    private var inviteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(config.invite ?? L("15분 이야기 나눠 주실 수 있나요?", comment: "Interview: invite to a 15-minute conversation"))
                .font(.headline)
            Text(L("연락처를 남기시면 개발자가 직접 연락드려요.", comment: "Interview: leave a contact and the developer reaches out"))
                .font(.body)
                .foregroundStyle(.secondary)
            if config.offersReward {
                Label(L("인터뷰해 주시면 이 앱 1개월 이용권을 드려요. 이미 평생 이용권이 있다면 개발자의 다른 앱 1개월 이용권을 드려요.",
                        comment: "Interview reward: one-month pass for this app (not lifetime); if they already own it for life, a one-month pass for another of the developer's apps"),
                      systemImage: "gift.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
            }
            Toggle(L("좋아요, 이야기할게요", comment: "Interview: yes, I'll talk"), isOn: $wantsInterview.animation(.snappy))
                .font(.body.weight(.semibold))
            if wantsInterview {
                Picker(L("연락 방법", comment: "Interview: how should the developer contact you (email, KakaoTalk, LINE …)"), selection: $channel) {
                    ForEach(channels) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .font(.body)
                TextField(channel.placeholder, text: $contact)
                    .autocorrectionDisabled()
                    #if os(iOS) || os(visionOS)
                    .textContentType(channel == .email ? .emailAddress : nil)
                    .keyboardType(channel == .email ? .emailAddress : .default)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.background))
                Label(L("인터뷰 연락에만 쓰고, 연락 뒤 지웁니다.", comment: "Interview: consent line — the contact is used only to arrange the interview and deleted afterwards"),
                      systemImage: "lock.fill")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.primary.opacity(0.04)))
    }

    private var buttons: some View {
        VStack(spacing: 4) {
            Button {
                submit()
                withAnimation { sent = true }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                    dismiss()
                }
            } label: {
                Text(L("보내기", comment: "Voice: send"))
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(hasAnswer ? AnyShapeStyle(.background) : AnyShapeStyle(.secondary))
                    .background(Capsule().fill(hasAnswer ? Color.primary : Color.primary.opacity(0.06)))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(!hasAnswer)
            Button(L("다음에", comment: "Voice: not now")) { dismiss() }
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    /// 보내기는 기다리지 않는다 — 못 가면(오프라인 · iCloud 없음) 그 답은 놓친다. 다시 묻지 않는다.
    private func submit() {
        guard !submitted else { return }
        submitted = true
        let contact = wantsInterview ? channel.contact(contact) : ""
        let type = LeeoInterview.recordType(contact: contact)
        let message = LeeoInterview.message(source: source, use: LeeoChoice.message(useChoice?.title, text: use),
                                            useQuestion: useQuestion)
        var lines = LeeoInterview.contextLines(source: source, use: useChoice, engagement: engagement)
        if !contact.isEmpty { lines.append("연락 방법: \(channel.rawValue)") }
        if !contact.isEmpty, config.offersReward { lines.append("보상 안내: 1개월 이용권(월 구독 1개월 무료) · 평생 보유자는 다른 앱 1개월") }
        LeeoAnalyticsCenter.track(.custom(name: "interview_sent:\(type)", parameters: [:]))
        Task.detached {
            do {
                try await LeeoFeedbackService(spec: Spec.self).submit(
                    type: type, message: message,
                    deviceInfo: LeeoFeedbackService.composeDeviceInfo(base: LeeoFeedbackService.baseDeviceInfo(),
                                                                      extra: lines),
                    contactEmail: contact)
            } catch {
                print("⚠️ [LeeoInterview.submit] 설문을 보내지 못했습니다: \(error)")
            }
        }
    }
}

// MARK: - 핵심 행동 뒤에 묻기

struct LeeoInterviewModifier<Spec: LeeoAppSpec>: ViewModifier {
    let policy: LeeoInterviewPolicy
    let engagement: LeeoEngagement
    let delay: Double
    @State private var showing = false
    @State private var waiting = false

    private static var stageID: String { "interview" }

    func body(content: Content) -> some View {
        content
            .task { if LeeoInterview.isForced { await present() } }
            .onReceive(NotificationCenter.default.publisher(for: LeeoEngagement.coreActionNotification)) { _ in
                Task { @MainActor in await present() }
            }
            .onChange(of: showing) { _, now in if !now { LeeoPromptStage.shared.end(Self.stageID) } }
            .sheet(isPresented: $showing) {
                LeeoInterviewSheet<Spec>(engagement: engagement)
            }
    }

    @MainActor
    private func present() async {
        guard !showing, !waiting,
              LeeoInterview.shouldAsk(config: Spec.interview, policy: policy, engagement: engagement) else { return }
        waiting = true
        defer { waiting = false }
        // 저장 창이 닫히고 화면이 가라앉은 뒤에 — 창 위에 창을 띄우면 뜨지 않는다.
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        guard LeeoInterview.shouldAsk(config: Spec.interview, policy: policy, engagement: engagement),
              LeeoPromptStage.shared.begin(Self.stageID, .ask) else { return }
        showing = true
    }
}

public extension View {
    /// 오래 쓴 사람에게 핵심 행동 직후 한 번, 짧은 설문과 인터뷰 제안을 띄운다(`LeeoInterview`).
    /// 루트 화면에 단다. 끄거나 문구를 바꾸려면 Spec 의 `interview`.
    func leeoInterviewSurvey<Spec: LeeoAppSpec>(_ spec: Spec.Type,
                                                 policy: LeeoInterviewPolicy = .default,
                                                 engagement: LeeoEngagement = .shared,
                                                 delay: Double = 1.5) -> some View {
        modifier(LeeoInterviewModifier<Spec>(policy: policy, engagement: engagement, delay: delay))
    }
}
#endif
