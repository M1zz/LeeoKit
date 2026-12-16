//
//  LeeoFamilyStoreApps.swift
//  LeeoKit
//
//  "함께 쓰는 앱" 화면의 나머지 앱 전부. 카탈로그(`LeeoFamilyCatalog`)에는 긴 소개와 이야기가 있는
//  몇 개만 손으로 적어 두고, 내가 낸 앱 전부는 `family-apps.json` 에서 읽는다.
//  이름과 아이콘은 그 나라 App Store 에서 한 번에 받는다(스토어에 올라간 이름 그대로라 번역할 것이 없다).
//
//  그래서 앱을 새로 내면 `family-apps.json` 에 한 줄만 더하면 된다. 이미 나간 앱들도 하루 안에 그 앱을 보여 준다.
//  그 나라 스토어에 없는 앱은 보이지 않는다.
//

#if !os(watchOS)
import SwiftUI

/// 화면에 세우는 앱 한 줄 - 목록의 앱과 그 나라 스토어의 이름 · 아이콘.
struct LeeoFamilyStoreApp: Identifiable, Equatable {
    let app: LeeoCrossPromoApp
    let listing: LeeoCrossPromoListing
    var id: String { app.id }
}

enum LeeoFamilyStoreApps {

    /// 세울 앱, 세울 순서대로. 자기 자신 · 카탈로그에 이미 카드가 있는 앱 · 그 나라 스토어에 없는 앱은 빠지고,
    /// 이 기기에서 받을 수 있는 앱이 앞에 선다. 그 안에서는 목록 순서를 따른다.
    static func arrange(_ catalog: LeeoCrossPromoCatalog,
                        listings: [String: LeeoCrossPromoListing],
                        myBundleID: String?,
                        myStoreID: String?,
                        known: Set<String>,
                        runsHere: (LeeoCrossPromoApp) -> Bool = { $0.runsOnThisDevice }) -> [LeeoFamilyStoreApp] {
        let shown = catalog.apps.compactMap { app -> LeeoFamilyStoreApp? in
            guard app.bundleID != myBundleID, app.appStoreID != myStoreID,
                  !known.contains(app.appStoreID),
                  let listing = listings[app.appStoreID] else { return nil }
            return LeeoFamilyStoreApp(app: app, listing: listing)
        }
        return shown.filter { runsHere($0.app) } + shown.filter { !runsHere($0.app) }
    }

    /// 목록을 (필요하면) 새로 받고, 그 나라 스토어에서 이름 · 아이콘을 받아 세운다.
    static func load<Spec: LeeoAppSpec>(for spec: Spec.Type) async -> [LeeoFamilyStoreApp] {
        await LeeoCrossPromoCatalog.refresh()
        guard let catalog = LeeoCrossPromoCatalog.cached() else { return [] }
        let known = Set(LeeoFamilyCatalog.apps.map(\.appStoreID))
        let wanted = catalog.apps.map(\.appStoreID).filter { !known.contains($0) }
        let listings = await LeeoCrossPromoListing.lookup(appStoreIDs: wanted)
        return arrange(catalog, listings: listings, myBundleID: Bundle.main.bundleIdentifier,
                       myStoreID: Spec.appStoreID, known: known)
    }
}

extension LeeoCrossPromoListing {

    /// 여러 앱을 한 번에. 열쇠는 App Store ID. 그 나라 스토어에 없는 앱은 결과에 없다.
    static func parseAll(_ data: Data) -> [String: LeeoCrossPromoListing] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else { return [:] }
        var out: [String: LeeoCrossPromoListing] = [:]
        for result in results {
            guard let id = (result["trackId"] as? NSNumber)?.stringValue,
                  let name = result["trackName"] as? String, !name.isEmpty else { continue }
            let icon = (result["artworkUrl512"] ?? result["artworkUrl100"]) as? String
            out[id] = LeeoCrossPromoListing(name: name, iconURL: icon.flatMap(URL.init(string:)))
        }
        return out
    }

    static func lookup(appStoreIDs ids: [String], session: URLSession = .shared) async -> [String: LeeoCrossPromoListing] {
        guard !ids.isEmpty else { return [:] }
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        var query = [URLQueryItem(name: "id", value: ids.joined(separator: ","))]
        if let region = Locale.current.region?.identifier, region.count == 2 {
            query.append(URLQueryItem(name: "country", value: region.lowercased()))
        }
        components.queryItems = query
        guard let url = components.url else { return [:] }
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 10)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return [:] }
        return parseAll(data)
    }
}

/// 나머지 앱 한 줄. 카탈로그 앱 카드(`LeeoFamilyAppCard`)와 같은 모양이고, 누르면 App Store 가 열린다.
struct LeeoFamilyStoreAppRow: View {
    @Environment(\.leeoStyle) private var style
    let item: LeeoFamilyStoreApp
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                icon
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.listing.name)
                        .font(.body).fontWeight(.semibold)
                        .foregroundStyle(style.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    // 못 받는 것은 못 받는다고 말한다 - 아이폰에서 맥 앱이면 "맥" 이 붙는다.
                    if !item.app.runsOnThisDevice {
                        HStack(spacing: 8) {
                            ForEach(item.app.platforms) { platform in
                                HStack(spacing: 4) {
                                    Image(systemName: platform.symbol).font(.caption2)
                                    Text(platform.label).font(.caption)
                                }
                            }
                        }
                        .foregroundStyle(style.textMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.up.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(style.textFaint)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .background(style.surfaceAlt)
            .clipShape(RoundedRectangle(cornerRadius: style.radiusLg))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.listing.name)
        .accessibilityHint(String(format: LeeoCrossPromoText.viewLabelFormat, item.listing.name))
    }

    private var icon: some View {
        let size: CGFloat = 44
        return AsyncImage(url: item.listing.iconURL) { image in
            image.resizable().interpolation(.high)
        } placeholder: {
            Color.secondary.opacity(0.15)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
#endif
