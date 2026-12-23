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
//      LeeoPlanLink<MyAppSpec> { LabeledContent("지금 쓰는 칸", value: tier.title) }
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
    /// 등급 표 머리.
    public static var grades: String { L("카드 등급", comment: "Member card: grade table header") }
    /// 등급 표 아래.
    public static var footnote: String {
        L("요금제와 응원 중 높은 쪽으로 카드가 정해져요. 폰을 기울여 보세요.",
          comment: "Member card: footnote under the grade table")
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

    public init<Row: View>(@ViewBuilder label: () -> Row) { self.label = AnyView(label()) }

    public var body: some View {
        if membership.grade != nil {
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

    public init() {}

    public var body: some View {
        if let grade = membership.grade {
            NavigationLink {
                LeeoMemberCardView<Spec>()
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(membership.cardTitle)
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

/// 내 카드를 크게 보이고, 그 아래 등급과 닿는 길을 적는다. 브론즈(응원만)는 이 화면에 올 수 없으니 적지 않는다.
public struct LeeoMemberCardView<Spec: LeeoAppSpec>: View {
    @ObservedObject private var membership = LeeoMembership.shared
    @Environment(\.leeoStyle) private var theme

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                if let grade = membership.grade {
                    LeeoMemberCard(appName: Spec.displayName,
                                   tier: membership.cardTitle,
                                   grade: grade,
                                   caption: membership.supporter?.title)
                        .frame(maxWidth: 340)
                        .padding(.top, 12)
                }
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
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(LeeoMemberCardText.entry)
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
