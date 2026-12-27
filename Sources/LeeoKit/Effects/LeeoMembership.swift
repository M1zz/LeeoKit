//
//  LeeoMembership.swift
//  LeeoKit
//
//  회원 카드 — 요금제(Plus · Pro · Max)를 구독하거나 산 사람에게만 있다. 응원만 한 사람에게는 없다(2026-12-23).
//  금속은 요금제가 정하고, 응원(커피 잔 수)이 더 높으면 그만큼 올라간다.
//
//      실버      Plus
//      골드      Pro, 또는 커피 30잔
//      플래티넘  Max, 커피 100잔, 또는 Pro 이면서 커피 30잔
//
//  카드는 설정의 요금제 줄을 눌러 들어간 화면에 있다. 앱은 지금 요금제를 보여 주는 줄을 감싸기만 한다 —
//  요금제가 없으면 감싼 줄이 그대로 보이고, 있으면 눌러서 카드로 들어간다.
//
//      LeeoPlanLink<MyAppSpec>(plan) { LabeledContent("지금 쓰는 요금제", value: tier.title) } plans: { PaywallView() }
//
//  `plan` 은 **앱이 아는 지금 요금제**(`LeeoPlan`)다. 무료면 nil. 카드 아래에 열린 기능과 '요금제 보기' 가 함께 선다(v3.99).
//  다른 쪽 앱에서 샀거나 언제나 평생 패스로 열린 사람은 이 앱에 영수증이 없으니, 앱이 넘겨 주어야 카드가 선다.
//
//  그런 줄이 없는 앱은 `LeeoMemberCardRow<MyAppSpec>()` 한 줄. 요금제 이름이 적힌 줄이고 산 사람에게만 선다.
//
//  요금제는 `LeeoStore` 가 권한을 읽을 때, 자체 스토어 앱은 `LeeoCelebration.noteOwned` 를 부를 때 저절로 적힌다.
//  응원은 `LeeoTipJar` 가 커피 잔 수를 맞출 때 적힌다. 앱이 따로 부를 것은 없다.
//

import SwiftUI

// MARK: - 등급

public enum LeeoCardGrade: Int, CaseIterable, Comparable, Sendable {
    case bronze = 1
    case silver
    case gold
    case platinum

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    public var title: String {
        switch self {
        case .bronze: return L("브론즈", comment: "Member card grade 1")
        case .silver: return L("실버", comment: "Member card grade 2")
        case .gold: return L("골드", comment: "Member card grade 3")
        case .platinum: return L("플래티넘", comment: "Member card grade 4")
        }
    }

    /// 이 등급에 닿는 길(등급 표에 한 줄).
    public var howTo: String {
        switch self {
        case .bronze: return L("커피 한 잔 이상 응원한 고마운 분", comment: "Member card grade 1: how to get it")
        case .silver: return L("Plus, 또는 커피 열 잔 응원", comment: "Member card grade 2: how to get it")
        case .gold: return L("Pro, 또는 커피 서른 잔 응원", comment: "Member card grade 3: how to get it")
        case .platinum: return L("Max, 커피 백 잔 응원, 또는 Pro 이면서 서른 잔 응원",
                                 comment: "Member card grade 4: how to get it")
        }
    }

    /// 요금제만으로 닿는 등급. 등급 이름을 모르는 단일 요금제(예: 프리미엄)는 골드다.
    public static func of(planID: String?) -> LeeoCardGrade? {
        guard let planID else { return nil }
        switch planID.lowercased() {
        case "plus": return .silver
        case "max": return .platinum
        default: return .gold
        }
    }

    /// 응원만으로 닿는 등급.
    public static func of(supporter: LeeoSupporterLevel?) -> LeeoCardGrade? {
        switch supporter {
        case nil: return nil
        case .supporter, .regular: return .bronze
        case .patron: return .silver
        case .companion: return .gold
        case .honorary: return .platinum
        }
    }

    /// 둘 중 높은 쪽. Pro 에 커피 30잔 이상이면 한 단계 위(플래티넘).
    public static func of(planID: String?, supporter: LeeoSupporterLevel?) -> LeeoCardGrade? {
        let plan = of(planID: planID)
        let tip = of(supporter: supporter)
        if plan == .gold, let supporter, supporter >= .companion { return .platinum }
        switch (plan, tip) {
        case let (a?, b?): return max(a, b)
        case let (a?, nil): return a
        case let (nil, b?): return b
        default: return nil
        }
    }

    // MARK: 금속

    /// 카드 바탕(위 · 아래).
    var metal: [Color] {
        switch self {
        case .bronze: return [Color(red: 0.55, green: 0.33, blue: 0.18), Color(red: 0.27, green: 0.14, blue: 0.07)]
        case .silver: return [Color(red: 0.70, green: 0.73, blue: 0.78), Color(red: 0.30, green: 0.32, blue: 0.37)]
        case .gold: return [Color(red: 0.85, green: 0.66, blue: 0.24), Color(red: 0.42, green: 0.28, blue: 0.06)]
        case .platinum: return [Color(red: 0.86, green: 0.88, blue: 0.93), Color(red: 0.36, green: 0.38, blue: 0.50)]
        }
    }

    /// 줄 아이콘 · 등급 표의 점 색.
    public var tint: Color { metal[0] }

    /// 포일의 세기 — 높은 등급일수록 무지개가 짙다.
    var foil: LeeoEffectLevel {
        switch self {
        case .bronze: return .subtle
        case .silver: return .regular
        case .gold: return .strong
        case .platinum: return .intense
        }
    }
}

// MARK: - 지금 내 등급

@MainActor
public final class LeeoMembership: ObservableObject {
    public static let shared = LeeoMembership()

    /// 지금 가진 요금제(산 것만). 무료면 nil.
    @Published public private(set) var planID: String?
    @Published public private(set) var planName: String?
    /// 리이오의 모든 앱에서 쌓인 응원 단계. 낸 적 없으면 nil.
    @Published public private(set) var supporter: LeeoSupporterLevel?

    private let defaults: UserDefaults
    private static let planIDKey = "leeo.membership.planID"
    private static let planNameKey = "leeo.membership.planName"
    private static let pointsKey = "leeo.membership.points"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        planID = defaults.string(forKey: Self.planIDKey)
        planName = defaults.string(forKey: Self.planNameKey)
        supporter = LeeoSupporterLevel.of(points: defaults.integer(forKey: Self.pointsKey))
    }

    /// 카드의 등급. 요금제가 없으면 카드도 없다 — 응원은 가진 카드를 올릴 뿐 새로 만들지 않는다.
    public var grade: LeeoCardGrade? {
        planID == nil ? nil : LeeoCardGrade.of(planID: planID, supporter: supporter)
    }

    /// 카드 가운데 큰 글자 — 요금제 이름, 요금제가 없으면 "고마운 사람".
    public var cardTitle: String { planName ?? LeeoMemberCardText.thanks }

    /// 산 요금제를 적는다. nil 이면 지운다(구독이 끝남). 개발 · TestFlight 강제 해제로는 부르지 않는다.
    public func notePlan(id: String?, name: String?) {
        guard planID != id || planName != name else { return }
        planID = id
        planName = id == nil ? nil : name
        defaults.set(planID, forKey: Self.planIDKey)
        defaults.set(planName, forKey: Self.planNameKey)
    }

    /// 응원 잔 수를 적는다.
    public func noteSupporter(points: Int) {
        let level = LeeoSupporterLevel.of(points: points)
        guard level != supporter else { return }
        supporter = level
        defaults.set(points, forKey: Self.pointsKey)
    }
}

// MARK: - 문구

public enum LeeoMemberCardText {
    /// 설정 줄 이름.
    public static var entry: String { L("내 회원 카드", comment: "Member card: settings entry") }
    /// 요금제 없이 응원만 한 사람의 카드 이름.
    public static var thanks: String { L("고마운 사람", comment: "Member card: title for someone who only tipped") }
    /// 카드 아래, 앱의 요금제 화면을 여는 단추.
    public static var seePlans: String { L("요금제 보기", comment: "Support ask: button that opens the app's plans (paywall)") }
    /// 등급 표 머리.
    public static var grades: String { L("카드 등급", comment: "Member card: grade table header") }
    /// 등급 표 아래.
    public static var footnote: String {
        L("요금제와 응원 중 높은 쪽으로 카드가 정해져요. 폰을 기울여 보세요.",
          comment: "Member card: footnote under the grade table")
    }
}

// MARK: - 앱이 아는 지금 요금제

/// 지금 쓰는 유료 요금제와 그것이 여는 것들. 무료면 만들지 않는다(nil).
public struct LeeoPlan {
    /// 그 요금제에서 열린 기능 하나. 페이월에 적은 말과 같은 말을 쓴다.
    public struct Feature {
        /// SF Symbol 이름.
        public let icon: String
        public let title: String
        public let detail: String?

        public init(icon: String, title: String, detail: String? = nil) {
            self.icon = icon
            self.title = title
            self.detail = detail
        }

        /// 페이월에 쓰던 잠금 기능 그대로.
        public init(_ feature: some LeeoProFeature) {
            self.init(icon: feature.leeoIcon, title: feature.leeoTitle, detail: feature.leeoDetail)
        }
    }

    /// 카드의 금속을 정한다: "plus" 실버, "max" 플래티넘, 나머지 골드.
    public let id: String
    /// 카드 가운데 큰 글자. 예: "Pro"
    public let name: String
    /// 카드 아래 한 문장. 없어도 된다.
    public let summary: String?
    /// 새로 열린 것부터, 아래 요금제에서 열린 것까지.
    public let features: [Feature]

    public init(id: String, name: String, summary: String? = nil, features: [Feature]) {
        self.id = id
        self.name = name
        self.summary = summary
        self.features = features
    }
}

#if !os(watchOS)

// MARK: - 설정 줄

/// 앱의 요금제 줄을 감싼다. 요금제를 구독하거나 산 사람은 눌러서 회원 카드로 들어가고, 아니면 줄이 그대로 보인다.
/// `NavigationStack` 안에서 쓴다.
public struct LeeoPlanLink<Spec: LeeoAppSpec>: View {
    @ObservedObject private var membership = LeeoMembership.shared
    /// 앱이 `LeeoPlanLink<MyAppSpec> { … }` 처럼 Spec 하나만 적게, 줄의 타입은 여기서 감춘다.
    private let label: AnyView
    /// 앱이 요금제를 넘겼을 때의 카드 화면. 넘겼는데 무료면 nil 이고, 그때는 줄이 그대로 보인다.
    private let card: LeeoMemberCardView<Spec>?
    private let followsReceipt: Bool

    /// 앱이 아는 요금제로 카드를 세운다. `plans` 는 앱의 요금제 화면(페이월) — '요금제 보기' 가 시트로 띄운다.
    public init<Row: View, Plans: View>(_ plan: LeeoPlan?, @ViewBuilder label: () -> Row,
                                        @ViewBuilder plans: @escaping () -> Plans) {
        self.label = AnyView(label())
        card = plan.map { LeeoMemberCardView($0, plans: plans) }
        followsReceipt = false
    }

    /// 카드 아래에 구독을 다루는 단추(구독 관리 · 평생으로 바꾸기)를 함께 둔다 — 설정의 요금제 칸에서 이리로 옮겨 온 줄이다.
    public init<Row: View, Plans: View, Manage: View>(_ plan: LeeoPlan?, @ViewBuilder label: () -> Row,
                                                      @ViewBuilder plans: @escaping () -> Plans,
                                                      @ViewBuilder manage: @escaping () -> Manage) {
        self.label = AnyView(label())
        card = plan.map { LeeoMemberCardView($0, plans: plans, manage: manage) }
        followsReceipt = false
    }

    /// 이 앱의 영수증만 보고 카드를 세운다. 열린 기능과 요금제로 가는 길이 없으니 새로 쓰지 않는다.
    public init<Row: View>(@ViewBuilder label: () -> Row) {
        self.label = AnyView(label())
        card = nil
        followsReceipt = true
    }

    public var body: some View {
        if let card {
            NavigationLink { card } label: { label }
        } else if followsReceipt, membership.grade != nil {
            NavigationLink { LeeoMemberCardView<Spec>() } label: { label }
        } else {
            label
        }
    }
}

/// 요금제 이름이 적힌 한 줄. 요금제를 구독하거나 산 사람에게만 서고, 누르면 회원 카드가 나온다.
/// 지금 요금제를 보여 주는 줄이 이미 있는 앱은 이것 대신 그 줄을 `LeeoPlanLink` 로 감싼다.
public struct LeeoMemberCardRow<Spec: LeeoAppSpec>: View {
    @ObservedObject private var membership = LeeoMembership.shared
    private let plan: LeeoPlan?
    private let card: LeeoMemberCardView<Spec>
    private let followsReceipt: Bool

    /// 앱이 아는 요금제로 카드를 세운다. 무료(nil)면 줄이 없다.
    public init<Plans: View>(_ plan: LeeoPlan?, @ViewBuilder plans: @escaping () -> Plans) {
        self.plan = plan
        card = plan.map { LeeoMemberCardView($0, plans: plans) } ?? LeeoMemberCardView()
        followsReceipt = false
    }

    /// 이 앱의 영수증만 보고 카드를 세운다. 열린 기능과 요금제로 가는 길이 없으니 새로 쓰지 않는다.
    public init() {
        plan = nil
        card = LeeoMemberCardView()
        followsReceipt = true
    }

    private var grade: LeeoCardGrade? {
        plan.flatMap { .of(planID: $0.id, supporter: membership.supporter) }
            ?? (followsReceipt ? membership.grade : nil)
    }

    public var body: some View {
        if let grade {
            NavigationLink {
                card
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan?.name ?? membership.cardTitle)
                        Text(LeeoMemberCardText.entry)
                            .foregroundStyle(.secondary)
                    }
                    .font(.body)
                } icon: {
                    Image(systemName: "creditcard.fill")
                        .foregroundStyle(grade.tint)
                }
            }
        }
    }
}

// MARK: - 카드 화면

/// 내 카드를 크게 보이고, 그 아래 열린 기능들과 '요금제 보기' 를 둔다.
/// 앱이 요금제를 넘기지 않으면(옛 방식) 등급과 닿는 길을 적는다. 브론즈(응원만)는 이 화면에 올 수 없으니 적지 않는다.
public struct LeeoMemberCardView<Spec: LeeoAppSpec>: View {
    @ObservedObject private var membership = LeeoMembership.shared
    @Environment(\.leeoStyle) private var theme
    @State private var showsPlans = false
    private let plan: LeeoPlan?
    private let plans: (() -> AnyView)?
    /// 구독을 다루는 단추들(구독 관리 · 평생으로 바꾸기). '요금제 보기' 아래에 선다.
    private var manage: (() -> AnyView)?

    /// - Parameter plans: 앱의 요금제 화면(페이월). 시트로 뜨므로 닫기 단추가 있는 것을 넘긴다.
    public init<Plans: View>(_ plan: LeeoPlan, @ViewBuilder plans: @escaping () -> Plans) {
        self.plan = plan
        self.plans = { AnyView(plans()) }
    }

    /// - Parameter manage: 구독을 다루는 단추들. 구독 중이 아니면 아무것도 그리지 않으면 된다.
    public init<Plans: View, Manage: View>(_ plan: LeeoPlan, @ViewBuilder plans: @escaping () -> Plans,
                                           @ViewBuilder manage: @escaping () -> Manage) {
        self.plan = plan
        self.plans = { AnyView(plans()) }
        self.manage = { AnyView(manage()) }
    }

    /// 이 앱의 영수증만 보고 카드를 세운다. 열린 기능과 요금제로 가는 길이 없으니 새로 쓰지 않는다.
    public init() {
        plan = nil
        plans = nil
    }

    private var grade: LeeoCardGrade? {
        plan.map { .of(planID: $0.id, supporter: membership.supporter) } ?? membership.grade
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                if let grade {
                    LeeoMemberCard(appName: Spec.displayName,
                                   tier: plan?.name ?? membership.cardTitle,
                                   grade: grade,
                                   caption: membership.supporter?.title)
                        .frame(maxWidth: 340)
                        .padding(.top, 12)
                }
                if let plan {
                    opened(by: plan)
                } else {
                    gradeTable
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(plan?.name ?? LeeoMemberCardText.entry)
        .sheet(isPresented: $showsPlans) { plans?() }
    }

    private func opened(by plan: LeeoPlan) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            if let summary = plan.summary {
                Text(summary)
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
            }
            ForEach(plan.features.indices, id: \.self) { row(plan.features[$0]) }
            Button { showsPlans = true } label: {
                Text(LeeoMemberCardText.seePlans)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(theme.accent)
            .padding(.top, 8)
            if let manage {
                VStack(spacing: 12) { manage() }
                    .font(.body)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(theme.accent)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: 520, alignment: .leading)
    }

    private func row(_ feature: LeeoPlan.Feature) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: feature.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(feature.title).font(.body.weight(.semibold))
                if let detail = feature.detail {
                    Text(detail).font(.body).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var gradeTable: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(LeeoMemberCardText.grades)
                .font(.headline)
                .padding(.bottom, 10)
            ForEach(LeeoCardGrade.allCases.reversed().filter { $0 > .bronze }, id: \.self) { grade in
                HStack(spacing: 12) {
                    Circle()
                        .fill(LinearGradient(colors: grade.metal, startPoint: .top, endPoint: .bottom))
                        .frame(width: 18, height: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(grade.title).font(.body.weight(.semibold))
                        Text(grade.howTo).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if grade == membership.grade {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(theme.accent)
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
            }
            Text(LeeoMemberCardText.footnote)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 12)
        }
        .frame(maxWidth: 520, alignment: .leading)
    }
}

#if DEBUG
#Preview("카드 등급") {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(LeeoCardGrade.allCases, id: \.self) { grade in
                LeeoMemberCard(appName: "클립키보드", tier: grade == .bronze ? "고마운 사람" : "Pro",
                               grade: grade, caption: "단골")
                    .frame(width: 280)
            }
        }
        .padding(40)
    }
}
#endif
#endif
