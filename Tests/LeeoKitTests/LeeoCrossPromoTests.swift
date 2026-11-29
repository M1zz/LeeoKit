import XCTest
@testable import LeeoKit

final class LeeoCrossPromoTests: XCTestCase {

    private let day: TimeInterval = 24 * 60 * 60

    private func app(_ id: String, pairs: [String] = [], platforms: [LeeoFamilyPlatform] = [.iPhone, .iPad],
                     scheme: String? = nil) -> LeeoCrossPromoApp {
        LeeoCrossPromoApp(id: id, bundleID: "com.test.\(id)", appStoreID: "1\(abs(id.hashValue) % 100_000)",
                          platforms: platforms, scheme: scheme, pairs: pairs)
    }

    // MARK: - 빈도

    func test_처음_몇_번은_띄우지_않는다() {
        XCTAssertFalse(LeeoCrossPromoRule.isDue(launchCount: 4, daysSinceInstall: 30, lastShown: nil))
        XCTAssertFalse(LeeoCrossPromoRule.isDue(launchCount: 50, daysSinceInstall: 2, lastShown: nil))
        XCTAssertTrue(LeeoCrossPromoRule.isDue(launchCount: 5, daysSinceInstall: 3, lastShown: nil))
    }

    func test_한_번_띄우면_14일을_기다린다() {
        let now = Date()
        XCTAssertFalse(LeeoCrossPromoRule.isDue(launchCount: 20, daysSinceInstall: 30,
                                                lastShown: now.addingTimeInterval(-13 * day), now: now))
        XCTAssertTrue(LeeoCrossPromoRule.isDue(launchCount: 20, daysSinceInstall: 30,
                                               lastShown: now.addingTimeInterval(-14 * day), now: now))
    }

    func test_간격은_정책으로_바꿀_수_있다() {
        let now = Date()
        let policy = LeeoCrossPromoPolicy(minLaunches: 1, minDaysSinceInstall: 0, intervalDays: 30)
        XCTAssertFalse(LeeoCrossPromoRule.isDue(policy: policy, launchCount: 1, daysSinceInstall: 0,
                                                lastShown: now.addingTimeInterval(-20 * day), now: now))
    }

    // MARK: - 고르기

    func test_짝_순서대로_고르고_못_받는_앱은_뺀다() {
        let me = app("dalbit", pairs: ["mac-only", "burning", "ghost", "dalbit", "sunflower"])
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [
            me, app("burning"), app("sunflower"), app("mac-only", platforms: [.mac]),
        ])
        let picked = LeeoCrossPromoRule.candidates(
            for: me, in: catalog, shown: [:], opened: [],
            runsHere: { $0.platforms.contains(.iPhone) }, installed: { _ in false })
        XCTAssertEqual(picked.map(\.id), ["burning", "sunflower"], "맥 앱 · 목록에 없는 앱 · 자기 자신은 빠진다")
    }

    func test_깔린_앱과_눌러_본_앱은_다시_권하지_않는다() {
        let me = app("a", pairs: ["b", "c", "d"])
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [
            me, app("b", scheme: "bee"), app("c"), app("d"),
        ])
        let picked = LeeoCrossPromoRule.candidates(
            for: me, in: catalog, shown: [:], opened: ["c"],
            runsHere: { _ in true }, installed: { $0.scheme == "bee" })
        XCTAssertEqual(picked.map(\.id), ["d"])
    }

    func test_안_보여준_앱이_먼저_그다음은_가장_오래된_순() {
        let now = Date()
        let me = app("a", pairs: ["b", "c", "d", "e"])
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [me, app("b"), app("c"), app("d"), app("e")])
        let picked = LeeoCrossPromoRule.candidates(
            for: me, in: catalog,
            shown: ["b": now.addingTimeInterval(-10 * day), "c": now.addingTimeInterval(-40 * day), "e": now],
            opened: [], runsHere: { _ in true }, installed: { _ in false })
        XCTAssertEqual(picked.map(\.id), ["d", "c", "b", "e"])
    }

    func test_기록이_보여준_때와_누른_앱을_남긴다() {
        let name = "LeeoCrossPromoTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let history = LeeoCrossPromoHistory(defaults: defaults)
        XCTAssertNil(history.lastShown)
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        history.markShown("sunflower", at: when)
        history.markOpened("sunflower")
        XCTAssertEqual(history.lastShown, when)
        XCTAssertEqual(history.shown["sunflower"], when)
        XCTAssertEqual(history.opened, ["sunflower"])
    }

    // MARK: - 카탈로그 파일

    private var catalogFile: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("family-apps.json")
    }

    func test_공개_카탈로그가_읽히고_짝이_모두_카탈로그_안에_있다() throws {
        let catalog = try XCTUnwrap(LeeoCrossPromoCatalog.decode(Data(contentsOf: catalogFile)))
        XCTAssertGreaterThan(catalog.apps.count, 30)
        let ids = Set(catalog.apps.map(\.id))
        XCTAssertEqual(ids.count, catalog.apps.count, "id 가 겹치면 안 된다")
        XCTAssertEqual(Set(catalog.apps.map(\.bundleID)).count, catalog.apps.count, "번들 ID 로 자기를 찾는다")
        for app in catalog.apps {
            XCTAssertFalse(app.platforms.isEmpty, app.id)
            XCTAssertFalse(app.pairs.isEmpty, "\(app.id) 에 짝이 없다")
            for pair in app.pairs {
                XCTAssertTrue(ids.contains(pair), "\(app.id) → \(pair) 가 카탈로그에 없다")
                XCTAssertNotEqual(pair, app.id)
            }
            // 아이폰 앱이면 아이폰에서 받을 수 있는 짝이 하나는 있어야 카드가 뜬다.
            if app.platforms.contains(.iPhone) {
                XCTAssertTrue(app.pairs.contains { catalog.app(id: $0)?.platforms.contains(.iPhone) == true }, app.id)
            }
        }
    }

    func test_패스_목록과_카탈로그의_스토어_ID가_같다() throws {
        let catalog = try XCTUnwrap(LeeoCrossPromoCatalog.decode(Data(contentsOf: catalogFile)))
        for pass in LeeoForeverPassApps.embedded {
            XCTAssertEqual(catalog.app(bundleID: pass.bundleID)?.appStoreID, pass.appStoreID, pass.id)
        }
    }

    func test_빈_제공자_토큰은_없는_것으로_본다() throws {
        let json = #"{"providerToken":" ","apps":[{"id":"a","bundleID":"x.a","appStoreID":"12","platforms":["iPhone"],"pairs":[]},{"id":"b","bundleID":"x.b","appStoreID":"id9","platforms":["iPhone"]}]}"#
        let catalog = try XCTUnwrap(LeeoCrossPromoCatalog.decode(Data(json.utf8)))
        XCTAssertNil(catalog.providerToken)
        XCTAssertEqual(catalog.apps.map(\.id), ["a"], "숫자가 아닌 스토어 ID 는 뺀다")
    }

    // MARK: - 스토어 정보

    func test_스토어_조회_결과에서_이름과_아이콘을_읽는다() {
        let json = #"{"resultCount":1,"results":[{"trackName":"햇빛바라기: 햇빛 산책 기록","artworkUrl512":"https://example.com/512.png"}]}"#
        let listing = LeeoCrossPromoListing.parse(Data(json.utf8))
        XCTAssertEqual(listing?.name, "햇빛바라기: 햇빛 산책 기록")
        XCTAssertEqual(listing?.iconURL?.absoluteString, "https://example.com/512.png")
        XCTAssertNil(LeeoCrossPromoListing.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8)), "그 나라에 없는 앱")
    }
}

final class LeeoStoreCampaignTests: XCTestCase {

    func test_보낸_앱은_번들_ID_마지막_마디() {
        XCTAssertEqual(LeeoStoreCampaign.sourceSlug(bundleID: "com.leeo.sunflower"), "sunflower")
        XCTAssertEqual(LeeoStoreCampaign.sourceSlug(bundleID: "com.Ysoup.TokenMemo"), "tokenmemo")
        XCTAssertEqual(LeeoStoreCampaign.sourceSlug(bundleID: nil), "unknown")
    }

    func test_캠페인_이름은_40자_안이고_자리는_늘_남는다() {
        XCTAssertEqual(LeeoStoreCampaign.campaignToken(surface: .promo, source: "sunflower"), "sunflower-promo")
        let long = LeeoStoreCampaign.campaignToken(surface: .handoff, source: String(repeating: "a", count: 60))
        XCTAssertEqual(long.count, 40)
        XCTAssertTrue(long.hasSuffix("-handoff"))
    }

    func test_주소에_pt_ct_mt가_붙는다() throws {
        let url = try XCTUnwrap(LeeoStoreCampaign.url(appStoreID: "6758931631", surface: .family,
                                                      source: "lullabyrecipe", providerToken: "123456"))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "/app/id6758931631")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        XCTAssertEqual(items["pt"], "123456")
        XCTAssertEqual(items["ct"], "lullabyrecipe-family")
        XCTAssertNotNil(items["mt"] ?? nil)
    }

    func test_제공자_토큰이_없으면_pt를_빼고_ct는_남긴다() throws {
        let url = try XCTUnwrap(LeeoStoreCampaign.url(appStoreID: "1", surface: .pass, source: "x", providerToken: nil))
        XCTAssertFalse(url.absoluteString.contains("pt="))
        XCTAssertTrue(url.absoluteString.contains("ct=x-pass"))
        XCTAssertNil(LeeoStoreCampaign.url(appStoreID: "id1", surface: .pass, source: "x", providerToken: nil))
    }

    func test_스토어_페이지는_자리마다_다른_id() {
        XCTAssertNotEqual(LeeoStorePage(appStoreID: "1", surface: .promo).id,
                          LeeoStorePage(appStoreID: "1", surface: .family).id)
    }
}
