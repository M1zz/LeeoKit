//
//  LeeoSettingsSystem.swift
//  LeeoKit
//
//  설정 화면의 공통 시스템 — 어느 앱을 열어도 같은 자리에 같은 줄.
//  칸 순서 · 줄 순서 · 문구 · 심볼은 여기서 정하고, 앱은 고유 설정만 끼운다.
//
//      요금제와 응원   지금 쓰는 요금제 · 올리기 · 개발자 응원하기 · 선물하기   (무료 앱은 개발자 응원하기 한 줄)
//      앱 고유 설정    앱이 채운다
//      지원            피드백 보내기 · 리뷰 남기기 · 앞으로 만들 기능 · 친구에게 소개하기
//      정보            Siri와 단축어 · 함께 쓰는 앱 · 내 데이터는 어디에 · 약관 · 버전
//
//  요금제가 있는 앱:
//      LeeoSettingsList(MyAppSpec.self) {
//          LeeoPlanSection<MyAppSpec>(tiers: ["Plus", "Pro"], plan: plans.tier.plan,
//                                     tipJar: plans.tipJar, gifts: plans.store.gifts) {
//              PaywallView()
//          } manage: {
//              if plans.subscription != nil { Button("구독 관리") { … } }
//          }
//      } content: {
//          Section("알림") { … }          // 그 앱만의 설정
//      }
//
//  요금제가 없는 무료 앱:
//      LeeoSettingsList(MyAppSpec.self) { LeeoCheerSection<MyAppSpec>(tipJar: tipJar) } content: { … }
//
//  설정을 `Form` 이나 자체 틀로 그리는 앱은 뼈대 대신 칸만 가져다 쓴다:
//      LeeoPlanSection<MyAppSpec>(…) … 앱의 칸들 … LeeoSupportSections<MyAppSpec>()
//
//  구독 관리 · 평생으로 바꾸기는 내 회원 카드 안(`manage`)에, 구매 복원 · 코드 사용은 요금제 화면 아래에 있다.
//  설정의 요금제 칸에는 두지 않는다 — 한 칸에 네 줄까지다.
//

import SwiftUI

// MARK: - 문구

public enum LeeoSettingsText {
    public static var support: String { L("지원", comment: "Settings section header: feedback, review, roadmap, share. Must read differently from the 'Plan & Support' header above it, so use the word for feedback") }
    public static var about: String { L("정보", comment: "Settings section header: shortcuts, other apps, privacy, legal links, version") }
    public static var currentPlan: String { L("지금 쓰는 요금제", comment: "Settings row: the plan the user is on now. The value (Free, Plus, Pro) is shown next to it") }
    public static var gift: String { L("선물하기", comment: "Gift: settings entry") }
    public static var free: String { L("무료", comment: "Plan name for someone who has not bought anything") }

    /// 올리기 줄의 글. 낮은 것부터 적은 등급 이름(`["Plus", "Pro"]`)과 지금 등급 이름(무료면 nil)으로 정한다.
    /// 무료: "Plus · Pro 보기" · 중간: "Pro로 올리기" · 맨 위거나 목록에 없는 등급: nil(줄이 없다).
    public static func upgradeTitle(tiers: [String], current: String?) -> String? {
        guard let top = tiers.last else { return nil }
        guard let current else {
            return String(format: L("%@ 보기", comment: "Settings row for a free user: opens the plans screen. %@ = plan names like 'Plus · Pro'"),
                          tiers.joined(separator: " · "))
        }
        guard let index = tiers.firstIndex(where: { $0.caseInsensitiveCompare(current) == .orderedSame }),
              index < tiers.count - 1 else { return nil }
        return String(format: L("%@로 올리기", comment: "Settings row for someone on a lower plan: move up to the top plan. %@ = plan name like 'Pro'"), top)
    }
}

// MARK: - 줄 이름표

/// 설정 한 줄의 이름표: 글은 검정(기본 글자색), 심볼만 앱 색.
/// `Button` · `Link` · `ShareLink` 안의 `Label` 은 글까지 앱 색으로 물들어, 화면을 여는 줄과 색이 갈린다.
/// 누르는 줄은 모두 이것을 쓴다 — 앱 고유 설정의 줄도 같다. 지우기처럼 위험한 줄(`role: .destructive`)은 `Label` 그대로 둔다.
///
///     Button { importing = true } label: { LeeoRowLabel("가져오기", systemImage: "square.and.arrow.down") }
public struct LeeoRowLabel: View {
    let title: Text
    private let systemImage: String

    /// 앱의 번역 파일에서 찾는 글.
    public init(_ title: LocalizedStringKey, systemImage: String) {
        self.title = Text(title)
        self.systemImage = systemImage
    }

    /// 이미 번역된 글. `String` 으로 받으면 그냥 적은 글까지 이쪽으로 와서 번역이 빠진다 — `Text` 처럼 제네릭으로 받는다.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String) {
        self.title = Text(verbatim: String(title))
        self.systemImage = systemImage
    }

    public var body: some View {
        // `.primary` 는 단추 안에서 앱 색으로 풀린다. `Color.primary` 여야 검정이다.
        Label { title.foregroundStyle(Color.primary) } icon: { Image(systemName: systemImage) }
    }
}

public extension View {
    /// 누르는 줄을 줄답게: 맥의 목록은 단추마다 회색 테두리를 둘러 다른 줄과 어긋난다.
    /// 앱이 설정에 넣는 단추에도 붙인다: `Button { … } label: { LeeoRowLabel(…) }.leeoSettingsRow()`. 맥 말고는 그대로다.
    @ViewBuilder
    func leeoSettingsRow() -> some View {
        #if os(macOS)
        buttonStyle(LeeoSettingsRowButtonStyle())
        #else
        self
        #endif
    }
}

#if os(macOS)
/// 테두리 없이, 글자 옆 빈 곳을 눌러도 눌리는 줄.
private struct LeeoSettingsRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}
#endif

#if !os(watchOS)

// MARK: - 설정 뼈대

/// 설정 화면 전체. 맨 위 칸(요금제와 응원)과 앱 고유 설정을 받고, 지원 · 정보 칸은 스스로 단다.
public struct LeeoSettingsList<Spec: LeeoAppSpec, Top: View, Content: View>: View {
    private let showInbox: Bool
    private let top: Top
    private let content: Content

    /// - Parameters:
    ///   - showInbox: 개발자(마스터 모드) 인박스 줄을 늘 보일지. 버전을 일곱 번 누르면 어차피 선다.
    ///   - top: `LeeoPlanSection`(요금제가 있는 앱) 또는 `LeeoCheerSection`(무료 앱).
    ///   - content: 그 앱만의 설정 칸들.
    ///   - spec: 앱 계약. 타입으로 넘긴다 — `LeeoSettingsList(MyAppSpec.self) { … } content: { … }`.
    public init(_ spec: Spec.Type, showInbox: Bool = false,
                @ViewBuilder top: () -> Top, @ViewBuilder content: () -> Content) {
        self.showInbox = showInbox
        self.top = top()
        self.content = content()
    }

    public var body: some View {
        List {
            top
            content
            LeeoSupportSections<Spec>(showInbox: showInbox)
        }
        #if os(macOS)
        // 맥의 시트는 내용 크기를 따르는데 목록은 제 높이가 없다. 정해 주지 않으면 제목과 닫기만 남고 접힌다.
        .frame(minWidth: 460, minHeight: 560)
        #endif
    }
}

// MARK: - 지원 · 정보

/// 지원 칸과 정보 칸. 모든 앱에서 같은 줄이 같은 순서로 선다. `List` · `Form` 안에 둔다.
public struct LeeoSupportSections<Spec: LeeoAppSpec>: View {
    private let showInbox: Bool
    private let emailFallback: ((String, String) -> Bool)?

    public init(showInbox: Bool = false, emailFallback: ((String, String) -> Bool)? = nil) {
        self.showInbox = showInbox
        self.emailFallback = emailFallback
    }

    public var body: some View {
        Section {
            LeeoSupportSection<Spec>(part: .support, emailFallback: emailFallback)
        } header: {
            Text(LeeoSettingsText.support)
        }
        Section {
            LeeoSupportSection<Spec>(part: .about, showInbox: showInbox)
        } header: {
            Text(LeeoSettingsText.about)
        }
    }
}

// MARK: - 요금제와 응원

/// 설정 맨 위 칸. 지금 쓰는 요금제 → 올리기 → 개발자 응원하기 → 선물하기, 언제나 이 차례로 네 줄까지.
public struct LeeoPlanSection<Spec: LeeoAppSpec>: View {
    private let tiers: [String]
    private let plan: LeeoPlan?
    private let tipJar: LeeoTipJar?
    private let gifts: [LeeoGiftStore]
    private let plans: () -> AnyView
    private let manage: () -> AnyView
    @State private var showsPlans = false

    /// - Parameters:
    ///   - tiers: 파는 등급 이름, 낮은 것부터. 예: `["Plus", "Pro"]`, 등급이 하나면 `["Pro"]`.
    ///   - plan: 앱이 아는 지금 요금제. 무료면 nil.
    ///   - tipJar: 팁. 판매 중인 팁이 있어야 줄이 선다.
    ///   - gifts: 파는 선물. 보낼 수 있는 것이 있어야 줄이 선다.
    ///   - plans: 요금제 화면. 시트로 뜨므로 닫기 단추가 있는 것을 넘긴다.
    ///   - manage: 내 회원 카드 아래에 둘 구독 단추(구독 관리 · 평생으로 바꾸기). 없으면 비운다.
    public init<Plans: View, Manage: View>(tiers: [String], plan: LeeoPlan?, tipJar: LeeoTipJar? = nil,
                                           gifts: [LeeoGiftStore] = [],
                                           @ViewBuilder plans: @escaping () -> Plans,
                                           @ViewBuilder manage: @escaping () -> Manage) {
        self.tiers = tiers
        self.plan = plan
        self.tipJar = tipJar
        self.gifts = gifts
        self.plans = { AnyView(plans()) }
        self.manage = { AnyView(manage()) }
    }

    public init<Plans: View>(tiers: [String], plan: LeeoPlan?, tipJar: LeeoTipJar? = nil,
                             gifts: [LeeoGiftStore] = [], @ViewBuilder plans: @escaping () -> Plans) {
        self.init(tiers: tiers, plan: plan, tipJar: tipJar, gifts: gifts, plans: plans, manage: { EmptyView() })
    }

    public var body: some View {
        Section {
            currentRow
                .sheet(isPresented: $showsPlans) { plans() }
            if let title = LeeoSettingsText.upgradeTitle(tiers: tiers, current: plan?.name) {
                Button { showsPlans = true } label: {
                    LeeoRowLabel(title, systemImage: "arrow.up.circle")
                }
                .leeoSettingsRow()
            }
            if let tipJar {
                LeeoTipJarLink<Spec>(tipJar: tipJar)
            }
            LeeoGiftLink<Spec>(gifts: gifts)
        } header: {
            Text(LeeoTipText.planSection)
        }
    }

    /// 무료면 눌러서 요금제 화면으로, 산 사람은 내 회원 카드로.
    @ViewBuilder
    private var currentRow: some View {
        if plan != nil {
            LeeoPlanLink<Spec>(plan) { currentLabel } plans: { plans() } manage: { manage() }
        } else {
            Button { showsPlans = true } label: { currentLabel }
                .leeoSettingsRow()
        }
    }

    private var currentLabel: some View {
        Label {
            HStack {
                Text(LeeoSettingsText.currentPlan).foregroundStyle(Color.primary)
                Spacer(minLength: 8)
                Text(plan?.name ?? LeeoSettingsText.free).foregroundStyle(Color.secondary)
            }
        } icon: {
            Image(systemName: "creditcard")
        }
    }
}

/// 요금제가 없는 무료 앱의 맨 위 칸: 개발자 응원하기 한 줄. 판매 중인 팁이 없으면 칸째로 없다.
public struct LeeoCheerSection<Spec: LeeoAppSpec>: View {
    @ObservedObject private var tipJar: LeeoTipJar

    public init(tipJar: LeeoTipJar) {
        self.tipJar = tipJar
    }

    public var body: some View {
        if tipJar.isAvailable {
            // 한 줄뿐이라 칸 제목을 달지 않는다 — 줄 이름이 곧 하는 일이다.
            Section {
                LeeoTipJarLink<Spec>(tipJar: tipJar)
            }
        }
    }
}

// MARK: - 선물하기 줄

/// 설정의 '선물하기' 줄. 들어가면 칸 · 기간을 고르고 선물하는 한 화면(`LeeoGiftPickerView`)이다.
/// 보낼 수 있는 선물도, 보낸 선물도 없으면 줄이 없다.
public struct LeeoGiftLink<Spec: LeeoAppSpec>: View {
    private let gifts: [LeeoGiftStore]
    @State private var showsSupport = false

    public init(gifts: [LeeoGiftStore]) {
        self.gifts = gifts
    }

    private var senders: [LeeoGiftStore] {
        gifts.filter { $0.isAvailable || $0.pendingCount > 0 || !$0.sentGifts.isEmpty }
    }

    public var body: some View {
        // 선물 상품은 앱이 뜬 뒤에 온다. 적힌 순서대로 불러오므로 처음과 마지막을 지켜보면 다 온 것을 안다.
        if let first = gifts.first, let last = gifts.last {
            LeeoGiftStoreWatcher(first: first, last: last) { link }
        }
    }

    @ViewBuilder
    private var link: some View {
        let senders = self.senders
        if !senders.isEmpty {
            NavigationLink {
                LeeoGiftPickerView<Spec>(gifts: senders, showsRedeemLink: false,
                                         onContactSupport: { showsSupport = true })
                    .sheet(isPresented: $showsSupport) {
                        NavigationStack {
                            LeeoFeedbackView<Spec>(initialType: .bug,
                                                   extraInfo: gifts.flatMap(\.supportLines),
                                                   initialCategory: .purchase)
                        }
                    }
            } label: {
                Label(LeeoSettingsText.gift, systemImage: "gift")
            }
        }
    }
}

/// 선물 스토어가 바뀌면 안쪽을 다시 그린다.
private struct LeeoGiftStoreWatcher<Content: View>: View {
    @ObservedObject var first: LeeoGiftStore
    @ObservedObject var last: LeeoGiftStore
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}

#endif
