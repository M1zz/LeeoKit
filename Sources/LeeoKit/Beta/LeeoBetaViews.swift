//
//  LeeoBetaViews.swift
//  LeeoKit
//
//  베타 테스터 화면 — 모집(App Store 빌드)과 테스터 안내(TestFlight 빌드).
//  `LeeoSupportSection` 이 계약에 `beta` 가 있으면 `LeeoBetaRow` 를 저절로 세운다.
//
//  모집 화면은 받는 것보다 **하는 일을 먼저** 적는다 — 권한만 보고 들어오는 사람을 거른다.
//

#if !os(watchOS)
import SwiftUI

/// 설정 지원 칸의 한 줄. 테스트 빌드면 "베타 테스터" 안내, 아니면 조건이 맞는 사람에게만 모집.
public struct LeeoBetaRow<Spec: LeeoAppSpec>: View {
    @State private var isBeta: Bool
    @State private var invites: Bool

    /// ⚠️ 무엇을 보일지 **처음 그릴 때** 정한다. 아무것도 안 그리는 뷰의 `.task` 는 돌지 않는다.
    ///    테스트 빌드인지는 `bootstrap` 이 미리 물어 둔다(`LeeoBeta.knownBetaBuild`).
    public init() {
        let beta = LeeoBeta.knownBetaBuild ?? false
        _isBeta = State(initialValue: beta)
        let sent = LeeoFeedbackService(spec: Spec.self).sentFeedback
        _invites = State(initialValue: LeeoBeta.audience(
            config: Spec.beta, isBetaBuild: beta, dismissed: LeeoBeta.isInviteDismissed,
            recruiting: LeeoBeta.isRecruiting,
            hasAdoptedFeedback: sent.contains { $0.adoption != nil }, hasSentFeedback: !sent.isEmpty,
            launchCount: LeeoEngagement.shared.launchCount) != nil)
    }

    public var body: some View {
        if let config = Spec.beta {
            if isBeta {
                NavigationLink(destination: LeeoBetaTesterView(config: config)) {
                    HStack {
                        Label(LeeoBetaText.tester, systemImage: "testtube.2")
                        Spacer()
                        LeeoBetaBadge()
                    }
                }
            } else if invites {
                NavigationLink(destination: LeeoBetaInviteView(config: config) { invites = false }) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(LeeoBetaText.become, systemImage: "testtube.2")
                        Text(LeeoBetaText.pitch)
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .task {
                    // 미리 묻기 전에 그렸으면 여기서 다시 — 테스트 빌드면 모집 대신 테스터 줄.
                    if await LeeoBeta.isBetaBuild() { isBeta = true }
                }
            }
        }
    }
}

/// 베타 테스터 제안 — 조건이 맞는 사람에게 한 번, 다른 카드와 같은 가운데 카드로.
/// 묻는 것(`.ask`)이라 이번 실행에 이미 무언가 물었거나 떠 있으면 다음 실행으로 미룬다.
struct LeeoBetaInviteHost: ViewModifier {
    @State private var config: LeeoBetaConfig?
    @State private var audience: LeeoBetaAudience = .frequent
    /// 이야기 페이지 — 카드 위에 앱 안 Safari 로. 닫으면 카드가 그대로 있다.
    @State private var story: URL?
    /// 테스트 빌드를 처음 연 사람에게 입장권을 건네는 중.
    @State private var welcoming = false
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let stageID = "betaInvite"
    private static let welcomeID = "betaWelcome"

    func body(content: Content) -> some View {
        content
            .overlay {
                if let config {
                    LeeoPromptScrim(onDismiss: { self.config = nil }) {
                        LeeoBetaInviteCard(audience: audience,
                                           onJoin: { LeeoBeta.trackJoin(); openURL(config.testFlightURL); self.config = nil },
                                           onStory: { story = LeeoBeta.storyURL(config) },
                                           onLater: { self.config = nil })
                    }
                    .leeoPromptTransition()
                }
            }
            #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
            .overlay {
                if welcoming {
                    LeeoStageScreen(kind: .beta(app: LeeoAppDisplayName.resolve(fallback: ""), title: LeeoBetaText.tester, stub: LeeoBetaText.ticketStub),
                                    title: LeeoBetaText.welcome, lines: [LeeoBetaText.benefitEarly],
                                    button: L("좋아요", comment: "Celebration: close button")) {
                        welcoming = false
                        LeeoPromptStage.shared.end(Self.welcomeID)
                    }
                    .onAppear {
                        AccessibilityNotification.Announcement(LeeoBetaText.welcome + " " + LeeoBetaText.benefitEarly).post()
                    }
                }
            }
            #endif
            .leeoSafariSheet(url: $story)
            .animation(LeeoPromptAnimation.present, value: config)
            .onChange(of: config) { _, now in if now == nil { LeeoPromptStage.shared.end(Self.stageID) } }
            .task {
                await welcome()
                await check()
            }
    }

    /// 테스트 빌드를 처음 연 사람에게 한 번 — 입장권. 앱이 이 장면을 켰을 때만.
    /// 앱을 처음 켠 때(온보딩)와 다른 화면이 떠 있을 때는 다음 실행으로 미룬다.
    @MainActor
    private func welcome() async {
        let defaults = UserDefaults.standard
        guard LeeoBeta.registration != nil, LeeoStagePolicy.plays(.betaWelcome, reduceMotion: reduceMotion),
              !defaults.bool(forKey: LeeoBeta.welcomedKey), LeeoEngagement.shared.launchCount > 1,
              await LeeoBeta.isBetaBuild() else { return }
        try? await Task.sleep(for: .seconds(1))
        guard !LeeoPromptStage.shared.isAppPresenting(),
              LeeoPromptStage.shared.begin(Self.welcomeID, .notice) else { return }
        defaults.set(true, forKey: LeeoBeta.welcomedKey)
        welcoming = true
    }

    @MainActor
    private func check() async {
        let defaults = UserDefaults.standard
        guard let registration = LeeoBeta.registration, !defaults.bool(forKey: LeeoBeta.offeredKey),
              LeeoEngagement.shared.launchCount > 1 else { return }
        // 공지 · 새 버전 · 축하가 먼저 뜰 틈을 준다.
        try? await Task.sleep(for: .seconds(6))
        for _ in 0..<30 where LeeoCelebration.shared.current != nil {
            try? await Task.sleep(for: .seconds(1))
        }
        let isBeta = await LeeoBeta.isBetaBuild()
        let recruiting = await registration.refreshRecruiting()
        let sent = registration.sentFeedback()
        guard let audience = LeeoBeta.audience(config: registration.config, isBetaBuild: isBeta,
                                               dismissed: LeeoBeta.isInviteDismissed, recruiting: recruiting,
                                               hasAdoptedFeedback: sent.contains { $0.adoption != nil },
                                               hasSentFeedback: !sent.isEmpty,
                                               launchCount: LeeoEngagement.shared.launchCount),
              LeeoPromptStage.shared.begin(Self.stageID, .ask) else { return }
        defaults.set(true, forKey: LeeoBeta.offeredKey)
        self.audience = audience
        config = registration.config
        LeeoBeta.trackShown()
    }
}

/// 제안 카드 — 웹 페이지가 아니라 다른 안내와 같은 앱 카드. 받는 사람에 따라 첫 문장만 다르고,
/// 하는 일보다 **왜 당신에게 묻는지**를 먼저 말한다. 이야기 전체는 "이야기 읽어 보기" 로 Safari 에서.
struct LeeoBetaInviteCard: View {
    let audience: LeeoBetaAudience
    let onJoin: () -> Void
    let onStory: () -> Void
    let onLater: () -> Void

    var body: some View {
        LeeoPromptCard(
            eyebrow: LeeoBetaText.together, eyebrowSymbol: "person.2",
            title: LeeoBetaText.greeting(audience),
            message: LeeoBetaText.ask,
            primary: LeeoBetaText.joinTogether, primaryAction: onJoin,
            secondary: LeeoBetaText.later, secondaryAction: onLater,
            tertiary: LeeoBetaText.readStory, tertiaryAction: onStory
        ) {
            LeeoPromptAppIcon()
        } rows: {
            LeeoPromptRow(symbol: "text.bubble", text: LeeoBetaText.lightReport)
            LeeoPromptRow(symbol: "lock.open", text: LeeoBetaText.benefitFree)
            LeeoPromptRow(symbol: "graduationcap", text: LeeoBetaText.benefitGraduate)
        }
    }
}

/// 테스트 빌드에서 붙는 작은 배지.
public struct LeeoBetaBadge: View {
    public init() {}
    public var body: some View {
        Text(LeeoBetaText.badge)
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(Capsule().fill(Color.orange))
    }
}

/// 모집 화면 — 하는 일 → 받는 것 → 주의 → 참여.
public struct LeeoBetaInviteView: View {
    private let config: LeeoBetaConfig
    private let onDismiss: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var story: URL?

    public init(config: LeeoBetaConfig, onDismiss: @escaping () -> Void = {}) {
        self.config = config
        self.onDismiss = onDismiss
    }

    public var body: some View {
        List {
            Section {
                Text(LeeoBetaText.ask).font(.body)
            }
            Section(LeeoBetaText.duties) {
                Label(LeeoBetaText.dutyTask, systemImage: "checklist")
                Label(LeeoBetaText.anyFriction, systemImage: "hand.raised")
                Label(LeeoBetaText.dutyReport, systemImage: "camera.viewfinder")
                Label(LeeoBetaText.oneLineIsFine, systemImage: "text.bubble")
                Label(LeeoBetaText.resting, systemImage: "moon.zzz")
            }
            Section(LeeoBetaText.benefits) {
                Label(LeeoBetaText.benefitFree, systemImage: "lock.open")
                Label(LeeoBetaText.benefitEarly, systemImage: "sparkles")
                Label(LeeoBetaText.benefitGraduate, systemImage: "graduationcap")
            }
            Section {
                Label(LeeoBetaText.caution, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            Section {
                Button {
                    LeeoBeta.trackJoin()
                    openURL(config.testFlightURL)
                } label: {
                    Label(LeeoBetaText.join, systemImage: "arrow.up.forward.app")
                        .font(.headline)
                }
                Button { story = LeeoBeta.storyURL(config) } label: {
                    Label(LeeoBetaText.readStory, systemImage: "doc.text")
                }
                Button(role: .cancel) {
                    LeeoBeta.isInviteDismissed = true
                    onDismiss()
                    dismiss()
                } label: {
                    Text(LeeoBetaText.later)
                }
            }
        }
        .leeoSafariSheet(url: $story)
        .navigationTitle(LeeoBetaText.become)
        .task { LeeoBeta.trackShown() }
    }
}

/// 테스트 빌드의 안내 — 이번 과제가 어디 있고 어떻게 알리는지.
public struct LeeoBetaTesterView: View {
    private let config: LeeoBetaConfig
    @State private var story: URL?

    public init(config: LeeoBetaConfig) { self.config = config }

    public var body: some View {
        List {
            Section {
                HStack {
                    Text(LeeoBetaText.thanks).font(.headline)
                    Spacer()
                    LeeoBetaBadge()
                }
            }
            // 1. 이번 업데이트에서 특히 — 적어 둔 버전이면 그 목록, 아니면 TestFlight 의 "테스트할 내용".
            Section(LeeoBetaText.focusHeader) {
                if let focus = LeeoBeta.currentFocus(config) {
                    ForEach(focus, id: \.self) { Label($0, systemImage: "sparkles") }
                } else {
                    Label(LeeoBetaText.whereTask, systemImage: "sparkles")
                }
            }
            // 2. 늘 써 보면 좋은 것 — 이 앱의 핵심 흐름.
            if !config.everyday.isEmpty {
                Section(LeeoBetaText.everydayHeader) {
                    ForEach(config.everyday, id: \.self) { Label($0, systemImage: "checkmark.circle") }
                }
            }
            // 3. 과제 밖의 불편함도 — 평소처럼 쓰다 걸린 것이 가장 값진 보고일 때가 많다.
            Section {
                Label(LeeoBetaText.anyFriction, systemImage: "hand.raised")
            }
            Section(LeeoBetaText.howToReport) {
                Label(LeeoBetaText.screenshot, systemImage: "camera.viewfinder")
                Label(LeeoBetaText.oneLineIsFine, systemImage: "text.bubble")
                Label(LeeoBetaText.resting, systemImage: "moon.zzz")
            }
            Section {
                Label(LeeoBetaText.caution, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                Button { story = LeeoBeta.storyURL(config) } label: {
                    Label(LeeoBetaText.rules, systemImage: "doc.text")
                }
            }
        }
        .leeoSafariSheet(url: $story)
        .navigationTitle(LeeoBetaText.tester)
    }
}

enum LeeoBetaText {
    static var become: String { L("베타 테스터 되기", comment: "Beta: invite row and screen title") }
    static var focusHeader: String { L("이번 업데이트에서 특히", comment: "Beta tester screen: section header, what to test in this build") }
    static var everydayHeader: String { L("늘 써 보면 좋은 것", comment: "Beta tester screen: section header, core flows worth trying in every build") }
    static var anyFriction: String { L("쓰다가 불편하거나 헷갈렸던 것도 모두 좋은 보고예요. 작은 것도요.", comment: "Beta: everyday friction outside the task is welcome too") }
    static var together: String { L("함께 만들기", comment: "Beta invite card: small heading above the title") }
    static func greeting(_ audience: LeeoBetaAudience) -> String {
        switch audience {
        case .adopted: return L("보내 주신 의견이 앱을 바꿨어요", comment: "Beta invite card title for someone whose feedback was adopted")
        case .sentFeedback: return L("의견 보내 주셔서 고마워요", comment: "Beta invite card title for someone who sent feedback")
        case .frequent: return L("자주 써 주셔서 고마워요", comment: "Beta invite card title for someone who opens the app often")
        }
    }
    static var ask: String { L("혼자 만드는 앱이라, 매일 써 보는 분의 눈이 가장 큰 힘이 돼요. 새 버전을 먼저 써 보고 같이 다듬어 주실래요?", comment: "Beta invite card: the personal ask from the solo developer") }
    static var lightReport: String { L("2주에 한 번, 스크린샷 한 장과 한 줄이면 충분해요", comment: "Beta invite card: what testers do, kept light") }
    static var joinTogether: String { L("같이 만들기", comment: "Beta invite card: primary button, opens the TestFlight link") }
    static var readStory: String { L("이야기 읽어 보기", comment: "Beta invite card: opens the beta story page in Safari") }
    static var pitch: String { L("새 기능을 먼저 써 보고 같이 만들어 주세요", comment: "Beta: invite one-line pitch") }
    static var tester: String { L("베타 테스터", comment: "Beta: tester row and screen title") }
    static var welcome: String { L("베타 테스터가 되셨어요", comment: "Beta: title when someone opens a TestFlight build for the first time") }
    /// 입장권의 뜯는 쪽에 적는 것 — 지금 버전.
    static var ticketStub: String { "v" + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0") }
    static var badge: String { L("베타", comment: "Beta: small badge on the tester row (one short word)") }
    static var duties: String { L("하는 일", comment: "Beta: section header, what the tester does") }
    static var dutyTask: String { L("새 버전이 나오면 TestFlight 앱의 '테스트할 내용'을 해 봅니다", comment: "Beta duty: do the What to Test task") }
    static var dutyReport: String { L("2주에 한 번, 스크린샷을 찍어 짧게 알려 줍니다", comment: "Beta duty: report every two weeks") }
    static var oneLineIsFine: String { L("'문제 없었어요' 한 줄도 좋은 보고예요", comment: "Beta: a one-line 'no problems' report counts") }
    static var resting: String { L("두 주기 연속 보고가 없으면 쉬는 중이 되고, 언제든 다시 돌아올 수 있어요", comment: "Beta: inactive testers rest and can return") }
    static var benefits: String { L("받는 것", comment: "Beta: section header, what the tester gets") }
    static var benefitFree: String { L("테스트 버전에서는 모든 유료 기능을 무료로 씁니다", comment: "Beta benefit: paid features free in TestFlight") }
    static var benefitEarly: String { L("새 기능을 누구보다 먼저 봅니다", comment: "Beta benefit: early access") }
    static var benefitGraduate: String { L("6번의 테스트 주기를 함께하면 App Store 버전 1개월 이용권을 드려요", comment: "Beta benefit: one-month pass after six cycles (not lifetime)") }
    static var caution: String { L("테스트 버전은 불안정할 수 있어요. 중요한 데이터는 미리 백업해 두세요.", comment: "Beta: caution about unstable builds") }
    static var join: String { L("TestFlight로 참여하기", comment: "Beta: open the TestFlight public link") }
    static var rules: String { L("운영 규칙 보기", comment: "Beta: open the program rules page") }
    static var later: String { L("다음에 할게요", comment: "Beta: dismiss the invite") }
    static var thanks: String { L("고마워요! 지금 테스트 버전을 쓰고 계세요", comment: "Beta: tester screen header in a TestFlight build") }
    static var howToReport: String { L("보고하는 법", comment: "Beta: section header, how to report") }
    static var whereTask: String { L("이번 과제는 TestFlight 앱의 '테스트할 내용'에 있어요", comment: "Beta: where this cycle's task is") }
    static var screenshot: String { L("스크린샷을 찍으면 바로 TestFlight 피드백을 보낼 수 있어요", comment: "Beta: screenshot to send TestFlight feedback") }
}
#endif
