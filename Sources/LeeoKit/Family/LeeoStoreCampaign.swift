//
//  LeeoStoreCampaign.swift
//  LeeoKit
//
//  내 앱에서 **다른 내 앱**의 App Store 페이지를 여는 곳은 모두 여기를 지난다 —
//  함께 쓰는 앱 화면 · 일 넘기기 · 패스 목록 · 함께 쓰기 좋은 앱 카드.
//  그래야 App Store Connect ▸ 분석 ▸ 캠페인에서 "어느 앱의 어느 자리에서 몇 명이 받았나"가 보인다.
//
//      https://apps.apple.com/app/id<ID>?pt=<제공자 토큰>&ct=<보낸 앱>-<자리>&mt=8
//
//  앱 안 시트(`SKStoreProductViewController`)에는 같은 값을 매개변수로 넘긴다.
//
//  ⚠️ 제공자 토큰(pt)은 코드가 아니라 `family-apps.json` 의 `providerToken` 에 적는다.
//     App Store Connect ▸ 분석 ▸ 캠페인 ▸ 캠페인 링크 만들기에 나오는 `pt=` 숫자다.
//     거기 적으면 LeeoKit 을 올리지 않아도 이미 나간 앱들이 다음 날부터 붙여 보낸다.
//     비어 있으면 pt 없이 ct 만 붙는다 — Apple 은 pt 가 없는 링크를 캠페인으로 세지 않는다.
//

import SwiftUI
#if os(iOS) && !targetEnvironment(macCatalyst)
import StoreKit
import UIKit
#endif

/// 다른 앱으로 보내는 자리. 캠페인 이름(`ct`)의 뒷부분이 된다.
public enum LeeoStoreSurface: String, Sendable, CaseIterable {
    /// 설정의 "같은 사람이 만든 다른 앱" 화면.
    case family
    /// 일 넘기기(`LeeoAppHandoff`)에서 받는 앱이 안 깔려 있을 때.
    case handoff
    /// 성공한 순간 뒤에 한 번 뜨는 "함께 쓰기 좋은 앱" 카드.
    case promo
    /// 평생 패스 화면의 앱 목록.
    case pass
    /// 설정의 "친구에게 소개하기"로 친구에게 간 링크.
    case friend
    /// 앱이 그려 보낸 공유 카드(`LeeoShareCard`)의 QR · 링크.
    case shareCard = "card"
}

public enum LeeoStoreCampaign {

    /// Apple 이 받는 캠페인 이름 길이.
    static let campaignTokenLimit = 40

    /// 보낸 앱 — 번들 ID 의 마지막 마디를 소문자로(`com.leeo.sunflower` → `sunflower`).
    /// 카탈로그를 받지 못했어도 늘 같은 값이 나와야 해서 번들 ID 에서 바로 만든다.
    public static func sourceSlug(bundleID: String? = Bundle.main.bundleIdentifier) -> String {
        let last = bundleID?.split(separator: ".").last.map(String.init) ?? "unknown"
        let slug = last.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return slug.isEmpty ? "unknown" : slug
    }

    /// `<보낸 앱>-<자리>`, 40자 안. 넘치면 앱 쪽을 줄인다 — 자리는 늘 보이게.
    public static func campaignToken(surface: LeeoStoreSurface, source: String = sourceSlug()) -> String {
        let tail = "-" + surface.rawValue
        return String(source.prefix(campaignTokenLimit - tail.count)) + tail
    }

    /// App Store 의 종류 표시 — 8 은 iOS 앱, 12 는 맥 앱. 맥에서 여는 페이지는 맥 앱이다(이 기기에서 받을 수 있는 앱만 권한다).
    static var mediaType: String {
        #if os(macOS)
        return "12"
        #else
        return "8"
        #endif
    }

    /// 제공자 토큰. `family-apps.json` 에서 받아 둔 값, 없으면 nil.
    public static var providerToken: String? { LeeoCrossPromoCatalog.cachedProviderToken() }

    /// 캠페인 값이 붙은 App Store 주소.
    public static func url(appStoreID: String, surface: LeeoStoreSurface,
                           source: String = sourceSlug(),
                           providerToken: String? = LeeoStoreCampaign.providerToken) -> URL? {
        guard !appStoreID.isEmpty, appStoreID.allSatisfy(\.isNumber),
              var components = URLComponents(string: "https://apps.apple.com/app/id\(appStoreID)") else { return nil }
        var items: [URLQueryItem] = []
        if let providerToken, !providerToken.isEmpty { items.append(URLQueryItem(name: "pt", value: providerToken)) }
        items.append(URLQueryItem(name: "ct", value: campaignToken(surface: surface, source: source)))
        items.append(URLQueryItem(name: "mt", value: mediaType))
        components.queryItems = items
        return components.url
    }

    #if os(iOS) && !targetEnvironment(macCatalyst)
    /// 앱 안 App Store 시트에 넘길 값 — 주소의 pt · ct 와 같다.
    public static func productParameters(appStoreID: String, surface: LeeoStoreSurface,
                                         source: String = sourceSlug(),
                                         providerToken: String? = LeeoStoreCampaign.providerToken) -> [String: Any] {
        var parameters: [String: Any] = [
            SKStoreProductParameterITunesItemIdentifier: appStoreID,
            SKStoreProductParameterCampaignToken: campaignToken(surface: surface, source: source),
        ]
        if let providerToken, !providerToken.isEmpty {
            parameters[SKStoreProductParameterProviderToken] = providerToken
        }
        return parameters
    }
    #endif
}

// MARK: - 여는 일

/// 열어 줄 App Store 페이지 하나 — 어느 앱을, 어느 자리에서.
public struct LeeoStorePage: Identifiable, Equatable, Sendable {
    public let appStoreID: String
    public let surface: LeeoStoreSurface

    public init(appStoreID: String, surface: LeeoStoreSurface) {
        self.appStoreID = appStoreID
        self.surface = surface
    }

    public var id: String { "\(surface.rawValue)/\(appStoreID)" }
    public var url: URL? { LeeoStoreCampaign.url(appStoreID: appStoreID, surface: surface) }
}

public extension View {
    /// `page` 에 값을 넣으면 그 앱의 App Store 페이지를 연다 — 아이폰 · 아이패드는 앱 안 시트,
    /// 그 밖은 App Store 앱. 어느 쪽이든 캠페인 값이 붙는다. 다 하면 nil 로 돌린다.
    func leeoStorePage(_ page: Binding<LeeoStorePage?>) -> some View {
        modifier(LeeoStorePageModifier(page: page))
    }
}

struct LeeoStorePageModifier: ViewModifier {
    @Binding var page: LeeoStorePage?
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        // 빈 컨트롤러의 뷰는 투명해도 터치를 받는다. 이 판이 화면 위에 얹히면(예: 빈 overlay 에 건 `.leeoCelebrations`)
        // 그 아래 버튼이 전부 죽으므로 터치를 받지 않게 한다. 띄운 스토어 시트는 따로 서므로 영향이 없다.
        content.background(LeeoStoreSheet(page: $page) { url in openURL(url) }.allowsHitTesting(false))
        #else
        content.onChange(of: page) { _, value in
            guard let value else { return }
            page = nil
            if let url = value.url { openURL(url) }
        }
        #endif
    }
}

#if os(iOS) && !targetEnvironment(macCatalyst)
/// 앱을 떠나지 않고 받게 App Store 시트를 띄운다. 못 불러오면 같은 캠페인 주소로 App Store 앱을 연다.
/// ⚠️ `SKStoreProductViewController` 는 모달로만 띄울 수 있어 SwiftUI sheet 에 넣지 않고 빈 컨트롤러에서 present 한다.
private struct LeeoStoreSheet: UIViewControllerRepresentable {
    @Binding var page: LeeoStorePage?
    let fallback: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard let page, host.presentedViewController == nil, host.view.window != nil else { return }
        let store = SKStoreProductViewController()
        store.delegate = context.coordinator
        host.present(store, animated: true)
        let parameters = LeeoStoreCampaign.productParameters(appStoreID: page.appStoreID, surface: page.surface)
        let url = page.url
        store.loadProduct(withParameters: parameters) { loaded, _ in
            guard !loaded else { return }
            DispatchQueue.main.async {
                store.dismiss(animated: true)
                self.page = nil
                if let url { fallback(url) }
            }
        }
    }

    final class Coordinator: NSObject, SKStoreProductViewControllerDelegate {
        var parent: LeeoStoreSheet
        init(_ parent: LeeoStoreSheet) { self.parent = parent }

        func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
            viewController.dismiss(animated: true)
            parent.page = nil
        }
    }
}
#endif
