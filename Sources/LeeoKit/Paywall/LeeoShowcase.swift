//
//  LeeoShowcase.swift
//  LeeoKit
//
//  **그림으로 파는 페이월 틀.** 글을 늘어놓지 않고, 기능이 적용된 화면 그림을 옆으로 넘겨 보인다.
//  틀 자체는 응원 · 선물과 같은 `LeeoPurchaseScaffold` 다. 여기서는 hero 자리에 그림 띠를 얹는다.
//
//    등급 고르기(있으면)           ← top
//    ┌──────────────────────┐
//    │   기능이 적용된 그림       │   ← 옆으로 넘긴다(점으로 몇 번째인지)
//    └──────────────────────┘
//    기능 이름 · 한 줄 설명
//    월간 · 연간 · 평생          ← plans. 첫 화면에 다 들어온다
//    ─── 스크롤해야 보임 ───
//    갱신 조건 · 복원 · 약관 · 비교  ← details
//    ════ 늘 떠 있음 ════
//    [ 구매 단추 ]               ← button. 본문 아래 제 자리에 늘 보인다
//
//  ⚠️ 머리말(앱 이름 · "프리미엄" · 미사여구)은 두지 않는다. 사용자는 지금 결제 화면에 와 있는 줄 안다.
//  ⚠️ 그림은 앱이 그린다(`LeeoShowcase(art:)`). 스크린샷 대신 SwiftUI 로 그리면 언어 · 다크 모드를 따라가고 용량이 들지 않는다.
//     그림이 없으면 큰 기호로 대신한다(`LeeoShowcase(systemImage:)`).
//
//  사용 예:
//      LeeoShowcasePaywall(showcases: [
//          LeeoShowcase(id: "planner", title: "연간 최적 플래너", detail: "남은 연차로 가장 긴 연휴를") { PlannerArt() },
//      ]) {
//          tierPicker
//      } plans: {
//          planRows
//      } button: {
//          buyButton
//      } details: {
//          termsAndLinks
//      }
//

import SwiftUI

/// 페이월에서 넘겨 보는 기능 한 장 — 그림 · 이름 · 한 줄 설명.
public struct LeeoShowcase: Identifiable {
    /// 장의 이름. 등급을 쓰는 앱이 기능 키(`LeeoTier.features`)로 주면 `LeeoPaywallView` 가 고른 등급의 장만 보인다.
    public let id: String
    public let title: String
    public let detail: String
    let art: AnyView

    /// 앱이 그린 그림으로. 그림은 카드 안(가로 꽉, 세로는 페이월이 정한 높이)에 놓인다.
    public init<Art: View>(id: String, title: String, detail: String, @ViewBuilder art: () -> Art) {
        self.id = id
        self.title = title
        self.detail = detail
        self.art = AnyView(art())
    }

    /// 그림 없이 — 큰 기호로 대신한다.
    public init(id: String, title: String, detail: String, systemImage: String, tint: Color? = nil) {
        self.init(id: id, title: title, detail: detail) {
            LeeoShowcaseSymbolArt(systemImage: systemImage, tint: tint)
        }
    }
}

/// 그림이 없는 기능의 그림 자리 — 큰 기호 하나.
struct LeeoShowcaseSymbolArt: View {
    let systemImage: String
    let tint: Color?
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 72, weight: .semibold))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint ?? theme.accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

/// 기능 그림을 옆으로 넘기는 띠. 아래 점이 몇 번째인지 알린다.
public struct LeeoShowcaseCarousel: View {
    let showcases: [LeeoShowcase]
    /// 그림 카드 높이
    let artHeight: CGFloat
    /// 그림을 그리는 높이. `artHeight` 가 이보다 낮으면 자르지 않고 통째로 줄여 보인다
    let drawnHeight: CGFloat
    @State private var current: String?
    @Environment(\.leeoStyle) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(showcases: [LeeoShowcase], artHeight: CGFloat = 260) {
        self.showcases = showcases
        self.artHeight = artHeight
        self.drawnHeight = artHeight
    }

    init(showcases: [LeeoShowcase], artHeight: CGFloat, drawnHeight: CGFloat) {
        self.showcases = showcases
        self.artHeight = artHeight
        self.drawnHeight = drawnHeight
    }

    public var body: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(showcases) { item in
                        page(item)
                            .containerRelativeFrame(.horizontal)
                            .id(item.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            if showcases.count > 1 { dots }
        }
        // 등급을 바꾸면 그림 묶음이 바뀐다 — 첫 장부터
        .onChange(of: showcases.map(\.id)) { _, ids in current = ids.first }
        .onAppear { if current == nil { current = showcases.first?.id } }
    }

    private func page(_ item: LeeoShowcase) -> some View {
        VStack(spacing: 14) {
            GeometryReader { proxy in
                let scale = artHeight / drawnHeight
                item.art
                    .frame(width: proxy.size.width / scale, height: drawnHeight)
                    .scaleEffect(scale)
                    .frame(width: proxy.size.width, height: artHeight)
            }
                .frame(height: artHeight)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous))
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(item.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(theme.text)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.body)
                        .foregroundStyle(theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 20)
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(showcases) { item in
                let on = item.id == (current ?? showcases.first?.id)
                Capsule()
                    .fill(on ? theme.accent : theme.textMuted.opacity(0.35))
                    .frame(width: on ? 18 : 7, height: 7)
                    .onTapGesture {
                        withAnimation(reduceMotion ? nil : .snappy) { current = item.id }
                    }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: current)
        .accessibilityElement()
        .accessibilityLabel(pageLabel)
        .accessibilityAdjustableAction { direction in
            guard let index = showcases.firstIndex(where: { $0.id == current }) else { return }
            let next = direction == .increment ? min(index + 1, showcases.count - 1) : max(index - 1, 0)
            current = showcases[next].id
        }
    }

    private var pageLabel: String {
        let index = (showcases.firstIndex { $0.id == current } ?? 0) + 1
        return "\(index) / \(showcases.count)"   // 숫자뿐이라 번역하지 않는다
    }
}

/// 그림으로 파는 페이월의 틀. 돈을 받는 화면의 한 틀(`LeeoPurchaseScaffold`)에 기능 그림 띠를 hero 로 얹은 것이다.
/// 앞 화면에 고르기 · 그림 · 요금이 다 들어오고, 구매 단추는 늘 떠 있다.
public struct LeeoShowcasePaywall<Top: View, Plans: View, Button: View, Details: View>: View {
    let showcases: [LeeoShowcase]
    let top: Top
    let plans: Plans
    let button: Button
    let details: Details
    let reason: String?
    @State private var topHeight: CGFloat = 0

    /// - Parameter reason: 어느 문턱에서 열렸는가. 주면 페이월이 뜰 때 `paywallShown(reason:)` 을 남긴다.
    ///   앱이 직접 남기고 있으면 주지 않는다(두 번 세지 않게).
    public init(showcases: [LeeoShowcase],
                reason: String? = nil,
                @ViewBuilder top: () -> Top,
                @ViewBuilder plans: () -> Plans,
                @ViewBuilder button: () -> Button,
                @ViewBuilder details: () -> Details) {
        self.showcases = showcases
        self.reason = reason
        self.top = top()
        self.plans = plans()
        self.button = button()
        self.details = details()
    }

    public var body: some View {
        LeeoPurchaseScaffold {
            VStack(spacing: 20) {
                top.padding(.horizontal, LeeoPurchaseScaffoldMetrics.margin)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
                if !showcases.isEmpty { LeeoFittedCarousel(showcases: showcases, topHeight: topHeight) }
            }
        } options: {
            plans
        } button: {
            button
        } details: {
            details
        }
        .onAppear {
            if let reason { LeeoAnalyticsCenter.track(.paywallShown(reason: reason)) }
        }
    }
}

/// 요금 줄이 첫 화면에 다 들어오게 그림 높이를 맞추는 띠. 자리가 넉넉하면 원래 높이 그대로다.
private struct LeeoFittedCarousel: View {
    let showcases: [LeeoShowcase]
    /// 그림 띠 위에 선 것(등급 고르기 등)의 높이
    let topHeight: CGFloat
    /// 그림을 뺀 띠의 높이(이름 · 설명 · 점)
    @State private var captionHeight: CGFloat = 0
    @Environment(\.leeoHeroRoom) private var room
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 그림이 그려지는 높이. 앱의 그림은 이 높이에 맞춰 있다
    private let drawnHeight: CGFloat = 240
    /// 아주 큰 글씨에서는 글과 요금에 자리를 더 내준다
    private var fullHeight: CGFloat { typeSize.isAccessibilitySize ? 150 : drawnHeight }

    private var artHeight: CGFloat {
        guard let room, captionHeight > 0 else { return fullHeight }
        // 이보다 낮으면 무슨 그림인지 알아볼 수 없다
        return min(max(room - topHeight - 20 - captionHeight, 110), fullHeight)
    }

    var body: some View {
        let art = artHeight
        LeeoShowcaseCarousel(showcases: showcases, artHeight: art, drawnHeight: drawnHeight)
            .onGeometryChange(for: CGFloat.self) { $0.size.height - art } action: { captionHeight = $0 }
    }
}
