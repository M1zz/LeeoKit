//
//  LeeoCelebration.swift
//  LeeoKit
//
//  **돈을 낸 순간에만, 한 번 축하한다.** 무료 사용자에게는 아무것도 띄우지 않는다.
//
//  - 방금 유료가 됐다(구매 · 선물 코드 · 등급 올림) → 콘페티 + "축하합니다! 이제 Pro입니다"
//  - 방금 팁(도네이션)을 보냈다                       → 콘페티 + "감사합니다! 보내 주신 응원으로 계속 다듬을게요."
//
//  이미 유료인 사람이 업데이트 · 새 기기 · 복원으로 다시 열었을 때는 띄우지 않는다 — 그건 새로 낸 게 아니다.
//  콘페티는 띄울 때마다 색 · 모양 · 터지는 자리가 무작위로 바뀌어 두세 번 팡팡 터진다(`LeeoConfetti`).
//
//  판정은 `LeeoStore`(결제) · `LeeoTipJar`(팁)가 알아서 한다. 앱이 할 일은 루트 화면에 한 줄뿐이다:
//
//      ContentView()
//          .leeoCelebrations(appName: MyAppSpec.displayName)
//

import SwiftUI

// MARK: - 순간

public enum LeeoCelebrationMoment: Equatable, Sendable {
    /// 앱을 쓰는 중에 유료 등급이 생겼거나 올랐다.
    case upgraded(tier: String)
    /// 팁(도네이션)을 보냈다.
    case donated

    /// 한꺼번에 오면 높은 쪽이 이긴다.
    var rank: Int {
        switch self {
        case .upgraded: return 1
        case .donated: return 0
        }
    }

    /// 머리 그림 — 유료가 되면 별, 응원에는 하트.
    var mark: LeeoDrawnMark.Kind {
        switch self {
        case .upgraded: return .star
        case .donated: return .heart
        }
    }

    var title: String {
        switch self {
        case .upgraded: return L("축하합니다!", comment: "Celebration: title right after becoming a paid user")
        case .donated: return L("감사합니다!", comment: "Celebration: title thanking a paid user")
        }
    }

    var lines: [String] {
        switch self {
        case .upgraded(let tier):
            return [String(format: L("이제 %@입니다", comment: "Celebration: you are now on this plan. %@ = plan name such as Pro or Plus"), tier),
                    L("응원해 주셔서 고마워요.", comment: "Celebration: thanks for supporting, under the plan line")]
        case .donated:
            return [L("보내 주신 응원으로 계속 다듬을게요.", comment: "Tip ask sheet: thanks body, the developer will keep improving the app")]
        }
    }
}

/// 카드 등급이 오른 일 — 어디서 어디로.
struct LeeoGradeRise: Equatable {
    var from: LeeoCardGrade
    var fromTier: String
    var to: LeeoCardGrade

    static func title(_ grade: LeeoCardGrade) -> String {
        String(format: L("이제 %@ 등급이에요", comment: "Celebration: member card grade went up. %@ = grade name such as Gold or Platinum"), grade.title)
    }
}

// MARK: - 판정

@MainActor
public final class LeeoCelebration: ObservableObject {
    public static let shared = LeeoCelebration()

    /// 지금 보여 줄 순간. 닫으면 nil.
    @Published public private(set) var current: LeeoCelebrationMoment?

    /// 지금 순간에 카드 등급도 올랐으면 그 앞뒤. 처음 유료가 된 것은 오른 것이 아니다.
    private(set) var rise: LeeoGradeRise?

    /// 한 실행 안에서 이미 축하한 등급 — 스토어가 여럿이어도 한 번만.
    private var upgradedThisRun: Set<String> = []

    init() {}

    private func show(_ moment: LeeoCelebrationMoment, rise: LeeoGradeRise? = nil) {
        if let current, current.rank > moment.rank { return }
        self.rise = rise
        current = moment
        LeeoPromptStage.shared.note("celebration")
    }

    /// 유료 등급을 알려 준다. `LeeoStore` 를 쓰면 저절로 불린다 — 자체 스토어를 쓰는 앱만 권한을 다시 읽은 뒤 부른다.
    /// `justNow` 일 때만(이 실행에서 생겼거나 올랐을 때) 축하한다. 이미 유료였으면 아무것도 띄우지 않는다.
    /// TestFlight · 개발 강제 해제처럼 산 게 아닌 권한으로는 부르지 않는다.
    public func noteOwned(tierID: String, tierName: String, justNow: Bool) {
        // 회원 카드가 읽는 요금제 — 축하하든 안 하든 적는다.
        let card = LeeoMembership.shared, before = card.grade, beforeTier = card.planName
        card.notePlan(id: tierID, name: tierName)
        guard justNow else { return }
        let key = "tier." + tierID
        guard !upgradedThisRun.contains(key) else { return }
        upgradedThisRun.insert(key)
        var rise: LeeoGradeRise?
        if let before, let after = card.grade, after > before {
            rise = LeeoGradeRise(from: before, fromTier: beforeTier ?? before.title, to: after)
        }
        show(.upgraded(tier: tierName), rise: rise)
    }

    /// 방금 팁을 보냈다. `LeeoTipJar` 가 새 팁을 셀 때 부른다.
    public func noteDonation() {
        show(.donated)
    }

    public func dismiss() { current = nil }
}

// MARK: - 화면

// 손목에는 띄우지 않는다.
#if !os(watchOS)
public extension View {
    /// 축하 · 감사를 이 화면 위에 띄운다. 앱의 루트(온보딩이 끝난 뒤 보이는 화면)에 한 번 붙인다.
    /// 화면에 쓰는 앱 이름은 번들의 현지화된 홈 화면 이름이다(지금 화면 언어). `appName` 은 그 이름이 없을 때만 쓴다 —
    /// 식별 이름(`Spec.appName`, 보통 한국어)을 넘겨도 영어 화면에 한국어 이름이 나오지 않는다.
    func leeoCelebrations(appName: String) -> some View {
        modifier(LeeoCelebrationHost(appName: appName))
    }
}

struct LeeoCelebrationHost: ViewModifier {
    let appName: String
    @ObservedObject private var center = LeeoCelebration.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                if let moment = center.current {
                    LeeoCelebrationView(moment: moment, appName: LeeoAppDisplayName.resolve(fallback: appName), rise: center.rise) { center.dismiss() }
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: center.current)
            // 개발자가 피드백 허브에서 쓴 공지가 있으면 가운데 카드로 한 번 (LeeoNotice).
            .modifier(LeeoNoticeHost())
            // 새 버전 · 좋아진 점은 띄우지 않는다 - 버전만 적어 두고, 설정의 한 줄에서 알린다 (LeeoUpdate).
            .leeoUpdateBanner()
            // 무언가를 해낸 직후, 2주에 한 번 — 함께 쓰기 좋은 내 앱 하나 (LeeoCrossPromo).
            .modifier(LeeoCrossPromoHost())
            // Siri 에게 할 말은 띄우지 않는다 — 설정의 'Siri와 단축어' 줄에서만 안내한다 (LeeoShortcuts).
            // 잘 쓰는 사람에게, 무언가를 해낸 순간 드물게 — 혼자 만드는 사람의 응원 부탁 (LeeoSupportAsk).
            .modifier(LeeoSupportAskHost())
            // 의견을 보냈거나 자주 여는 사람에게 한 번 — 베타 테스터 제안 (LeeoBeta).
            .modifier(LeeoBetaInviteHost())
    }
}

struct LeeoCelebrationView: View {
    let moment: LeeoCelebrationMoment
    var appName = ""
    var rise: LeeoGradeRise?
    let onClose: () -> Void
    /// 미리 보기 · 스크린샷용 — 콘페티를 이 시각(초)에 멈춘다.
    var confettiFrozenAt: Double? = nil
    @State private var markShown = false
    @Environment(\.leeoStyle) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        // 앱이 켠 장면이면 3D 연출로. 켜지 않았거나 동작 줄이기면 예전 카드 그대로.
        if let scene {
            LeeoStageScreen(kind: scene.kind, title: scene.title, lines: moment.lines,
                            button: L("좋아요", comment: "Celebration: close button"), onClose: onClose)
                .onAppear {
                    AccessibilityNotification.Announcement(([scene.title] + moment.lines).joined(separator: " ")).post()
                }
        } else {
            card
        }
        #else
        card
        #endif
    }

    #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
    /// 이 순간의 3D 장면. 등급이 올랐으면 재주조, 처음 유료가 됐으면 카드 탄생, 팁이면 엔딩 크레딧.
    private var scene: (kind: LeeoStageKind, title: String)? {
        guard confettiFrozenAt == nil else { return nil }
        func plays(_ s: LeeoStageScene) -> Bool { LeeoStagePolicy.plays(s, reduceMotion: reduceMotion) }
        switch moment {
        case .upgraded(let tier):
            guard !appName.isEmpty else { return nil }
            if let rise, plays(.gradeUp) {
                return (.gradeUp(app: appName, fromTier: rise.fromTier, from: rise.from, tier: tier, to: rise.to), LeeoGradeRise.title(rise.to))
            }
            guard plays(.celebrate) else { return nil }
            return (.celebrate(app: appName, tier: tier, grade: LeeoMembership.shared.grade ?? .gold), moment.title)
        case .donated:
            return plays(.tipThanks) ? (.tip(credits: .thanks), moment.title) : nil
        }
    }
    #endif

    private var card: some View {
        ZStack {
            LeeoScrim()
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            VStack(spacing: 14) {
                head
                    .scaleEffect(markShown || reduceMotion || confettiFrozenAt != nil ? 1 : 0.4)
                    .opacity(markShown || reduceMotion || confettiFrozenAt != nil ? 1 : 0)
                    .padding(.bottom, 2)
                Text(moment.title)
                    .font(.title2.bold())
                    .foregroundStyle(theme.text)
                ForEach(Array(moment.lines.enumerated()), id: \.offset) { index, line in
                    Text(line)
                        .font(index == 0 ? .body.weight(.semibold) : .body)
                        .foregroundStyle(index == 0 ? theme.text : theme.textMuted)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                LeeoPromptButton(title: L("좋아요", comment: "Celebration: close button"), filled: true, action: onClose)
                    .padding(.top, 4)
            }
            // 다른 카드와 같은 틀(`LeeoPromptMetrics`).
            .padding(LeeoPromptMetrics.padding)
            .frame(maxWidth: LeeoPromptMetrics.maxWidth)
            .background(RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous).fill(theme.surface))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)

            // 카드 위로 팡팡 — 매번 다르게. 동작 줄이기면 제자리에서 반짝이기만. 누름은 카드로 지나간다.
            LeeoConfetti(accent: theme.accent, reduceMotion: reduceMotion, frozenAt: confettiFrozenAt)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onAppear {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.1)) { markShown = true }
            AccessibilityNotification.Announcement(([moment.title] + moment.lines).joined(separator: " ")).post()
            #if canImport(UIKit) && !os(visionOS)
            HapticManager.shared.success()
            #endif
        }
    }

    /// 머리 그림. 유료가 되면 이제 내 것이 된 회원 카드를, 응원에는 하트를 보여 준다.
    @ViewBuilder private var head: some View {
        if case .upgraded(let tier) = moment, !appName.isEmpty {
            LeeoMemberCard(appName: appName, tier: tier)
                .frame(maxWidth: 240)
                .padding(.bottom, 6)
        } else {
            LeeoDrawnMark(kind: moment.mark, size: 80)
        }
    }
}

#if DEBUG
#Preview("축하 — 유료") {
    LeeoCelebrationView(moment: .upgraded(tier: "Pro"), appName: "클립키보드", onClose: {})
}

#Preview("감사 — 팁") {
    LeeoCelebrationView(moment: .donated, onClose: {})
        .preferredColorScheme(.dark)
}

#Preview("머리 그림") {
    HStack(spacing: 24) {
        LeeoDrawnMark(kind: .heart, size: 92)
        LeeoDrawnMark(kind: .star, size: 92)
        LeeoHeartMark(size: 40)
    }
    .padding()
}
#endif
#endif
