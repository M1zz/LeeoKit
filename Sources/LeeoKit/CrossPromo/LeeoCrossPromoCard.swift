//
//  LeeoCrossPromoCard.swift
//  LeeoKit
//
//  함께 쓰기 좋은 앱 카드 — 화면 아래에 작게, 한 장, 닫을 수 있게.
//  `.leeoCelebrations(appName:)` 가 단다. 앱이 따로 붙이지 않는다(두 번 달리면 두 번 뜬다).
//
//  흐름: 긍정 행동 기록 → 빈도 규칙(`LeeoCrossPromoRule.isDue`) → 짝 중 후보 → 그 나라 스토어에서
//  이름 · 아이콘을 받은 첫 앱 → 앱의 성공 화면이 가라앉은 뒤 카드 → [보기] 는 캠페인 값이 붙은 App Store 시트.
//  허브에서 세도록 `cross_promo_shown` · `cross_promo_opened` · `cross_promo_closed` 를 남긴다.
//

#if !os(watchOS)
import SwiftUI
import Combine

/// 카드에 쓰는 스토어 정보 — 이름과 아이콘은 그 나라 App Store 에 올라간 그대로.
struct LeeoCrossPromoListing: Equatable, Sendable {
    let name: String
    let iconURL: URL?

    static func parse(_ data: Data) -> LeeoCrossPromoListing? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let first = (json["results"] as? [[String: Any]])?.first,
              let name = first["trackName"] as? String, !name.isEmpty else { return nil }
        let icon = (first["artworkUrl512"] ?? first["artworkUrl100"]) as? String
        return LeeoCrossPromoListing(name: name, iconURL: icon.flatMap(URL.init(string:)))
    }

    /// 사용자가 보는 나라의 스토어에서 찾는다. 그 나라에 없는 앱이면 nil — 그 앱은 권하지 않는다.
    static func lookup(appStoreID: String, session: URLSession = .shared) async -> LeeoCrossPromoListing? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        var query = [URLQueryItem(name: "id", value: appStoreID)]
        if let region = Locale.current.region?.identifier, region.count == 2 {
            query.append(URLQueryItem(name: "country", value: region.lowercased()))
        }
        components.queryItems = query
        guard let url = components.url else { return nil }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return parse(data)
    }
}

struct LeeoCrossPromoOffer: Equatable {
    let app: LeeoCrossPromoApp
    let listing: LeeoCrossPromoListing
}

struct LeeoCrossPromoHost: ViewModifier {
    @State private var offer: LeeoCrossPromoOffer?
    @State private var storePage: LeeoStorePage?
    @State private var busy = false

    /// 손대지 않으면 이만큼 뒤에 걷힌다.
    private static let visibleFor: Duration = .seconds(15)
    /// 앱이 성공을 알리는 화면(체크 표시 · 토스트)이 먼저 지나가게.
    private static let settleDelay: Duration = .seconds(1.5)

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let offer {
                    LeeoCrossPromoCard(listing: offer.listing,
                                       onOpen: { open(offer) },
                                       onClose: { close(offer) })
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.4), value: offer)
            .onChange(of: offer) { _, now in if now == nil { LeeoPromptStage.shared.end("crossPromo") } }
            .leeoStorePage($storePage)
            .task { await LeeoCrossPromoCatalog.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: LeeoEngagement.significantEventNotification)) { _ in
                Task { @MainActor in await present() }
            }
    }

    @MainActor
    private func present() async {
        guard offer == nil, !busy else { return }
        busy = true
        defer { busy = false }

        let history = LeeoCrossPromoHistory()
        let engagement = LeeoEngagement.shared
        guard LeeoCrossPromoRule.isDue(launchCount: engagement.launchCount,
                                       daysSinceInstall: engagement.daysSinceInstall,
                                       lastShown: history.lastShown),
              let catalog = LeeoCrossPromoCatalog.cached(),
              let me = catalog.app(bundleID: Bundle.main.bundleIdentifier) else { return }

        let candidates = LeeoCrossPromoRule.candidates(
            for: me, in: catalog, shown: history.shown, opened: history.opened,
            installed: { app in app.scheme.map { LeeoAppHandoff.isInstalled(scheme: $0) } ?? false })

        // 그 나라 스토어에 없는 앱은 건너뛴다. 셋까지만 물어본다.
        for app in candidates.prefix(3) {
            guard let listing = await LeeoCrossPromoListing.lookup(appStoreID: app.appStoreID) else { continue }
            try? await Task.sleep(for: Self.settleDelay)
            for _ in 0..<20 where LeeoCelebration.shared.current != nil {
                try? await Task.sleep(for: .seconds(1))
            }
            // 앱 추천도 묻는 것 하나로 센다 — 이번 실행에 이미 무언가 물었으면 다음 해낸 순간으로.
            guard LeeoPromptStage.shared.begin("crossPromo", .ask) else { return }
            let shown = LeeoCrossPromoOffer(app: app, listing: listing)
            history.markShown(app.id)
            track("cross_promo_shown", app)
            offer = shown
            try? await Task.sleep(for: Self.visibleFor)
            if offer == shown { offer = nil }
            return
        }
    }

    private func open(_ shown: LeeoCrossPromoOffer) {
        LeeoCrossPromoHistory().markOpened(shown.app.id)
        track("cross_promo_opened", shown.app)
        offer = nil
        storePage = LeeoStorePage(appStoreID: shown.app.appStoreID, surface: .promo)
    }

    private func close(_ shown: LeeoCrossPromoOffer) {
        track("cross_promo_closed", shown.app)
        offer = nil
    }

    private func track(_ name: String, _ app: LeeoCrossPromoApp) {
        LeeoAnalyticsCenter.track(.custom(name: name, parameters: ["to": app.id]))
    }
}

struct LeeoCrossPromoCard: View {
    let listing: LeeoCrossPromoListing
    let onOpen: () -> Void
    let onClose: () -> Void
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(LeeoCrossPromoText.title)
                    .font(.caption)
                    .foregroundStyle(theme.textMuted)
                Text(listing.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(LeeoCrossPromoText.sameMaker)
                    .font(.caption2)
                    .foregroundStyle(theme.textMuted)
            }
            Spacer(minLength: 0)
            Button(action: onOpen) {
                Text(LeeoCrossPromoText.view)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(theme.accent))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(format: LeeoCrossPromoText.viewLabelFormat, listing.name))
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 32, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LeeoCrossPromoText.close)
        }
        .padding(.vertical, 10)
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(maxWidth: 520)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.regularMaterial))
        .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
    }

    private var icon: some View {
        AsyncImage(url: listing.iconURL) { image in
            image.resizable().interpolation(.high)
        } placeholder: {
            Color.secondary.opacity(0.15)
        }
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 48 * 0.225, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 48 * 0.225, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

enum LeeoCrossPromoText {
    static var title: String { L("이 앱과 함께 쓰기 좋은 앱", comment: "Cross-promo card: small heading above another app by the same developer that pairs well with this one") }
    static var sameMaker: String { L("같은 개발자가 만들었어요", comment: "Cross-promo card: small note that the suggested app is made by the same developer") }
    static var view: String { L("보기", comment: "Cross-promo card: button that opens the App Store page of the suggested app") }
    static var viewLabelFormat: String { L("App Store에서 %@ 보기", comment: "Cross-promo card: accessibility label of the view button. %@ = app name") }
    static var close: String { L("닫기", comment: "Sale banner: close button accessibility label") }
}
#endif
