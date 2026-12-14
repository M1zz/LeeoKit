//
//  LeeoSupportAsk.swift
//  LeeoKit
//
//  **모든 LeeoKit 앱이, 드물게, 앱이 분명히 도움이 된 순간에 응원을 부탁한다.** 앱이 할 일은 없다 —
//  `.leeoCelebrations` 가 이 카드를 함께 단다.
//
//  언제 (`LeeoSupportAskPolicy`)
//   - 실행 5번 · 설치 7일 · 해낸 일(`registerSignificantEvent`) 10번이 지난 뒤, **무언가를 막 해낸 순간**에만.
//   - 이번 실행에 다른 것(공지 · 축하 · 리뷰 · 질문 · 앱 추천 · 페이월)이 하나라도 떴으면 묻지 않는다. 하루 안에 리뷰를 물었어도.
//   - 횟수는 `LeeoTipAskPolicy` 그대로 — 물으면 60일, 팁을 낸 사람은 180일, '다음에' 세 번 · '다시 보지 않기' 면 끝.
//     앱이 직접 띄우는 부탁(`.leeoTipAsk` · `LeeoTipAskCard`)과 같은 기록이라 두 번 묻지 않는다.
//
//  무엇을 (`LeeoSupportAskPolicy.kind`)
//   - 유료 등급을 아직 다 갖지 않았고 요금제 화면을 열 수 있으면(`.leeoPaywallLink`) → 같은 부탁 + '요금제 보기'.
//   - 이미 다 가졌거나 유료 등급이 없고, 팁을 팔면 → 같은 부탁 + 팁 세 개.
//   - 둘 다 아니면 묻지 않는다.
//

import SwiftUI

// MARK: - 규칙 (순수 함수 — 시험이 여기를 본다)

public enum LeeoSupportAskKind: String, Sendable {
    /// 팁 세 개를 바로 고른다.
    case tip
    /// 요금제 화면을 연다.
    case purchase
}

public enum LeeoSupportAskPolicy {
    public static let minLaunches = 5
    public static let minDaysSinceInstall = 7
    public static let minSignificantEvents = 10
    /// 리뷰를 물은 뒤 이만큼(시간)은 묻지 않는다 — 같은 자리에서 두 가지를 부탁하지 않는다.
    public static let quietHoursAfterReview = 24

    /// 무엇을 부탁할까. nil 이면 부탁할 것이 없다.
    /// - Parameters:
    ///   - tipsOnSale: 팁 상품을 불러왔다.
    ///   - canSellPaidTier: 유료 등급을 팔고, 요금제 화면을 열 수 있다.
    ///   - ownsEverything: 가장 높은 유료 등급까지 가졌다.
    public static func kind(tipsOnSale: Bool, canSellPaidTier: Bool, ownsEverything: Bool) -> LeeoSupportAskKind? {
        if canSellPaidTier && !ownsEverything { return .purchase }
        return tipsOnSale ? .tip : nil
    }

    /// 지금 물어도 되는가.
    /// - Parameter quietLaunch: 이번 실행에 아직 아무것도 뜨지 않았다(`LeeoPromptStage.anythingThisLaunch` 의 반대).
    public static func isDue(launches: Int, daysSinceInstall: Int, significantEvents: Int,
                             quietLaunch: Bool, lastReviewAt: Date?,
                             lastAskedAt: Date?, lastTipAt: Date?, laters: Int, optedOut: Bool,
                             now: Date) -> Bool {
        guard quietLaunch,
              launches >= minLaunches,
              daysSinceInstall >= minDaysSinceInstall,
              significantEvents >= minSignificantEvents else { return false }
        if let lastReviewAt, now.timeIntervalSince(lastReviewAt) < TimeInterval(quietHoursAfterReview) * 3600 {
            return false
        }
        return LeeoTipAskPolicy.mayAsk(lastAskedAt: lastAskedAt, lastTipAt: lastTipAt, laters: laters,
                                       optedOut: optedOut, now: now)
    }
}

// MARK: - 카드를 띄우는 곳

#if !os(watchOS) && canImport(StoreKit)
struct LeeoSupportAskHost: ViewModifier {
    private struct Offer: Equatable {
        let kind: LeeoSupportAskKind
        let headline: String
        let tipJar: LeeoTipJar?
        let record: LeeoSupportAskRecord

        static func == (a: Offer, b: Offer) -> Bool { a.kind == b.kind && a.headline == b.headline }
    }

    @State private var offer: Offer?
    @State private var busy = false
    private static let stageID = "supportAsk"

    func body(content: Content) -> some View {
        content
            .overlay {
                if let offer {
                    ZStack {
                        Color.black.opacity(LeeoPromptMetrics.scrim)
                            .ignoresSafeArea()
                            .onTapGesture { close() }   // 답 없이 닫으면 '다음에' (카드가 사라질 때 적는다)
                            .accessibilityHidden(true)
                        card(offer)
                            .frame(maxWidth: LeeoPromptMetrics.maxWidth)
                            .background(LeeoSupportCardBackground())
                            .padding(24)
                            .accessibilityElement(children: .contain)
                            .accessibilityAddTraits(.isModal)
                    }
                    .leeoPromptTransition()
                }
            }
            .animation(LeeoPromptAnimation.present, value: offer)
            .onChange(of: offer) { _, now in if now == nil { LeeoPromptStage.shared.end(Self.stageID) } }
            .onReceive(NotificationCenter.default.publisher(for: LeeoEngagement.significantEventNotification)) { _ in
                Task { @MainActor in await present() }
            }
    }

    @ViewBuilder
    private func card(_ offer: Offer) -> some View {
        if offer.kind == .tip, let tipJar = offer.tipJar {
            LeeoTipAskSheet(tipJar: tipJar, moment: LeeoTipMoment(id: "leeo.support", message: offer.headline),
                            onClose: close)
        } else {
            LeeoPurchaseAskView(headline: offer.headline, record: offer.record, onPlans: {
                close()
                // 카드가 걷힌 뒤에 요금제 시트를 올린다.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    LeeoPaywallLink.open()
                }
            }, onClose: close)
        }
    }

    private func close() { offer = nil }

    @MainActor
    private func present() async {
        guard offer == nil, !busy else { return }
        busy = true
        defer { busy = false }

        let jars = LeeoTipJar.all
        let tipJar = jars.first(where: \.isAvailable) ?? jars.first
        let record = tipJar?.askRecord ?? LeeoSupportAskRecord(defaults: .standard, namespace: "support")
        let stores = LeeoStore.all
        let engagement = LeeoEngagement.shared
        func due() -> Bool {
            LeeoSupportAskPolicy.isDue(
                launches: engagement.launchCount, daysSinceInstall: engagement.daysSinceInstall,
                significantEvents: engagement.significantEventCount,
                quietLaunch: !LeeoPromptStage.shared.anythingThisLaunch,
                lastReviewAt: engagement.lastPromptDate(LeeoReviewRequest.promptID),
                lastAskedAt: record.lastAskedAt, lastTipAt: record.lastTipAt,
                laters: record.laters, optedOut: record.optedOut, now: Date())
        }
        guard due(), let kind = LeeoSupportAskPolicy.kind(
            tipsOnSale: tipJar?.isAvailable ?? false,
            canSellPaidTier: LeeoPaywallLink.canOpen && stores.contains { !$0.config.productIDs.isEmpty },
            ownsEverything: stores.contains(where: Self.ownsEverything)) else { return }

        // 앱이 성공을 알리는 화면(체크 표시 · 토스트)이 먼저 지나가게.
        try? await Task.sleep(for: .seconds(1.5))
        guard due(), LeeoPromptStage.shared.begin(Self.stageID, .ask) else { return }
        record.markAsked()
        LeeoAnalyticsCenter.track(.custom(name: "support_ask_shown", parameters: ["kind": kind.rawValue]))
        offer = Offer(kind: kind,
                      headline: String(format: L("함께한 지 %d일째예요", comment: "Support ask: headline, how many days this person has used the app. %d = days"),
                                       engagement.daysSinceInstall),
                      tipJar: tipJar, record: record)
    }

    /// 가장 높은 유료 등급까지 가졌는가. 등급이 없는 앱은 Pro 면 다 가진 것이다.
    @MainActor
    private static func ownsEverything(_ store: LeeoStore) -> Bool {
        guard store.hasPro else { return false }
        let tiers = store.config.gate.tiers
        return tiers.isEmpty || store.currentTierIndex == tiers.count - 1
    }
}

/// 부탁 카드의 바탕 — 공지 카드와 같은 조용한 카드.
private struct LeeoSupportCardBackground: View {
    @Environment(\.leeoStyle) private var theme
    var body: some View {
        RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous)
            .fill(theme.surface)
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
    }
}

#if DEBUG
#Preview("응원 부탁 — 요금제") {
    LeeoPurchaseAskView(headline: String(format: L("함께한 지 %d일째예요", comment: "Support ask: headline, how many days this person has used the app. %d = days"), 42),
                        record: LeeoSupportAskRecord(defaults: UserDefaults(suiteName: "preview.support")!, namespace: "preview"),
                        onPlans: {}, onClose: {})
        .frame(maxWidth: 400)
        .background(LeeoSupportCardBackground())
        .padding(24)
}
#endif
#endif
