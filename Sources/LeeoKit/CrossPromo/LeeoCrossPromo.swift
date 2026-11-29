//
//  LeeoCrossPromo.swift
//  LeeoKit
//
//  "이 앱과 함께 쓰기 좋은 앱" — 내 앱끼리 서로 알리는 카드 **한 장**.
//
//  목록도 광고판도 아니다. 사용자가 무언가를 해낸 직후(`LeeoEngagement.registerSignificantEvent()`)에
//  짝지어 둔 앱 하나를 작게 보여 주고, 닫으면 2주 동안 다시 나오지 않는다.
//  앱이 할 일은 없다 — `.leeoCelebrations(appName:)` 가 이 카드를 함께 단다 (→ README).
//
//  짝은 저장소 맨 위의 `family-apps.json` 에 있다. 앱 업데이트 없이 하루 안에 바뀐다.
//  카드의 앱 이름 · 아이콘은 그 나라 App Store 에서 받아 온다(스토어에 올라간 그 이름 그대로).
//
//  ⚠️ `pass-apps.json` 과 다른 파일이다. 그쪽은 "평생 패스가 열리는 앱" 이라는 약속이라
//     패스를 넣지 않은 앱이 섞이면 돈을 받고 안 열리는 앱을 보여 주게 된다.
//

import Foundation

// MARK: - 카탈로그

/// `family-apps.json` 의 앱 한 줄 — 내가 낸 앱 전부.
public struct LeeoCrossPromoApp: Identifiable, Equatable, Sendable, Decodable {
    public let id: String
    public let bundleID: String
    public let appStoreID: String
    public let platforms: [LeeoFamilyPlatform]
    /// 깔렸는지 보는 URL 스킴. 보내는 앱 Info.plist 의 `LSApplicationQueriesSchemes` 에 있어야 iOS 가 답해 준다.
    public let scheme: String?
    /// 이 앱을 쓰는 사람에게 권할 앱(id). 앞에 있을수록 먼저.
    public let pairs: [String]

    public init(id: String, bundleID: String, appStoreID: String, platforms: [LeeoFamilyPlatform],
                scheme: String? = nil, pairs: [String]) {
        self.id = id
        self.bundleID = bundleID
        self.appStoreID = appStoreID
        self.platforms = platforms
        self.scheme = scheme
        self.pairs = pairs
    }

    private enum CodingKeys: String, CodingKey { case id, bundleID, appStoreID, platforms, scheme, pairs }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        bundleID = try c.decode(String.self, forKey: .bundleID)
        appStoreID = try c.decode(String.self, forKey: .appStoreID)
        platforms = try c.decode([String].self, forKey: .platforms).compactMap(LeeoFamilyPlatform.init(rawValue:))
        scheme = try c.decodeIfPresent(String.self, forKey: .scheme).flatMap { $0.isEmpty ? nil : $0 }
        pairs = try c.decodeIfPresent([String].self, forKey: .pairs) ?? []
    }

    public var runsOnThisDevice: Bool { platforms.contains(where: \.isCurrentDevice) }
}

public struct LeeoCrossPromoCatalog: Equatable, Sendable, Decodable {
    public let providerToken: String?
    public let apps: [LeeoCrossPromoApp]

    static let remoteURL = URL(string: "https://raw.githubusercontent.com/M1zz/LeeoKit/main/family-apps.json")!
    private static let cacheKey = "leeo.crossPromo.catalog"
    private static let fetchedAtKey = "leeo.crossPromo.catalog.fetchedAt"
    private static let refreshInterval: TimeInterval = 24 * 60 * 60

    /// 스토어 ID 가 숫자가 아닌 줄은 조용히 뺀다.
    public static func decode(_ data: Data) -> LeeoCrossPromoCatalog? {
        guard let raw = try? JSONDecoder().decode(LeeoCrossPromoCatalog.self, from: data) else { return nil }
        let apps = raw.apps.filter { !$0.appStoreID.isEmpty && $0.appStoreID.allSatisfy(\.isNumber) }
        let token = raw.providerToken?.trimmingCharacters(in: .whitespaces)
        return LeeoCrossPromoCatalog(providerToken: token?.isEmpty == false ? token : nil, apps: apps)
    }

    public init(providerToken: String?, apps: [LeeoCrossPromoApp]) {
        self.providerToken = providerToken
        self.apps = apps
    }

    public func app(id: String) -> LeeoCrossPromoApp? { apps.first { $0.id == id } }
    public func app(bundleID: String?) -> LeeoCrossPromoApp? {
        guard let bundleID else { return nil }
        return apps.first { $0.bundleID == bundleID }
    }

    /// 받아 둔 목록. 한 번도 못 받았으면 nil — 그때는 카드를 띄우지 않는다.
    public static func cached(defaults: UserDefaults = .standard) -> LeeoCrossPromoCatalog? {
        defaults.data(forKey: cacheKey).flatMap(decode)
    }

    static func cachedProviderToken(defaults: UserDefaults = .standard) -> String? {
        cached(defaults: defaults)?.providerToken
    }

    /// 하루에 한 번 새 목록을 받는다. 실패하면 있던 목록을 그대로 둔다.
    public static func refresh(defaults: UserDefaults = .standard, session: URLSession = .shared,
                               now: Date = Date()) async {
        if let last = defaults.object(forKey: fetchedAtKey) as? Date,
           now.timeIntervalSince(last) < refreshInterval { return }
        let request = URLRequest(url: remoteURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let catalog = decode(data), !catalog.apps.isEmpty else { return }
        defaults.set(data, forKey: cacheKey)
        defaults.set(now, forKey: fetchedAtKey)
    }
}

// MARK: - 언제 · 무엇을 (순수 규칙)

/// 카드를 띄우는 빈도. 기본은 실행 5회 · 설치 3일이 지난 뒤, 14일에 한 번.
public struct LeeoCrossPromoPolicy: Sendable, Equatable {
    public var minLaunches: Int
    public var minDaysSinceInstall: Int
    public var intervalDays: Int

    public init(minLaunches: Int = 5, minDaysSinceInstall: Int = 3, intervalDays: Int = 14) {
        self.minLaunches = minLaunches
        self.minDaysSinceInstall = minDaysSinceInstall
        self.intervalDays = intervalDays
    }

    public static let `default` = LeeoCrossPromoPolicy()
}

public enum LeeoCrossPromoRule {

    /// 지금 띄워도 되는가 — 처음 몇 번은 그 앱에 집중하게 두고, 한 번 띄웠으면 간격을 지킨다.
    public static func isDue(policy: LeeoCrossPromoPolicy = .default, launchCount: Int, daysSinceInstall: Int,
                             lastShown: Date?, now: Date = Date()) -> Bool {
        guard launchCount >= policy.minLaunches, daysSinceInstall >= policy.minDaysSinceInstall else { return false }
        guard let lastShown else { return true }
        return now.timeIntervalSince(lastShown) >= TimeInterval(policy.intervalDays) * 24 * 60 * 60
    }

    /// 권할 앱 후보, 권할 순서대로. 짝 목록에서 자기 자신 · 목록에 없는 앱 · 이 기기에서 못 받는 앱 ·
    /// 이미 깔린 앱 · 이미 눌러 본 앱을 빼고, 아직 안 보여 준 앱이 짝 순서대로 먼저,
    /// 그다음은 가장 오래전에 보여 준 앱부터.
    public static func candidates(for me: LeeoCrossPromoApp, in catalog: LeeoCrossPromoCatalog,
                                  shown: [String: Date], opened: Set<String>,
                                  runsHere: (LeeoCrossPromoApp) -> Bool = { $0.runsOnThisDevice },
                                  installed: (LeeoCrossPromoApp) -> Bool) -> [LeeoCrossPromoApp] {
        var seen: Set<String> = [me.id]
        let eligible = me.pairs.compactMap { id -> LeeoCrossPromoApp? in
            guard seen.insert(id).inserted, !opened.contains(id), let app = catalog.app(id: id),
                  app.bundleID != me.bundleID, runsHere(app), !installed(app) else { return nil }
            return app
        }
        let fresh = eligible.filter { shown[$0.id] == nil }
        let again = eligible.filter { shown[$0.id] != nil }.sorted { shown[$0.id]! < shown[$1.id]! }
        return fresh + again
    }
}

// MARK: - 기록

/// 언제 무엇을 보여 줬고 무엇을 눌렀는지. 기기에만 남는다.
public struct LeeoCrossPromoHistory {
    private let defaults: UserDefaults
    private static let prefix = "leeo.crossPromo."

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public var lastShown: Date? { defaults.object(forKey: Self.prefix + "lastShown") as? Date }

    public var shown: [String: Date] {
        (defaults.dictionary(forKey: Self.prefix + "shown") as? [String: Double] ?? [:])
            .mapValues { Date(timeIntervalSince1970: $0) }
    }

    public var opened: Set<String> { Set(defaults.stringArray(forKey: Self.prefix + "opened") ?? []) }

    public func markShown(_ id: String, at now: Date = Date()) {
        var all = defaults.dictionary(forKey: Self.prefix + "shown") as? [String: Double] ?? [:]
        all[id] = now.timeIntervalSince1970
        defaults.set(all, forKey: Self.prefix + "shown")
        defaults.set(now, forKey: Self.prefix + "lastShown")
    }

    public func markOpened(_ id: String) {
        defaults.set(Array(opened.union([id])).sorted(), forKey: Self.prefix + "opened")
    }
}
