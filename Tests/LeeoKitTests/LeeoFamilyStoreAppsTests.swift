import XCTest
@testable import LeeoKit

#if !os(watchOS)
final class LeeoFamilyStoreAppsTests: XCTestCase {

    private func app(_ id: String, store: String, platforms: [LeeoFamilyPlatform] = [.iPhone, .iPad]) -> LeeoCrossPromoApp {
        LeeoCrossPromoApp(id: id, bundleID: "com.test.\(id)", appStoreID: store, platforms: platforms, pairs: [])
    }

    private func listing(_ name: String) -> LeeoCrossPromoListing {
        LeeoCrossPromoListing(name: name, iconURL: nil)
    }

    func test_자기_자신_카탈로그_앱_스토어에_없는_앱은_뺀다() {
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [
            app("me", store: "1"), app("known", store: "2"), app("missing", store: "3"), app("other", store: "4"),
        ])
        let listings = ["1": listing("나"), "2": listing("아는 앱"), "4": listing("다른 앱")]
        let shown = LeeoFamilyStoreApps.arrange(catalog, listings: listings, myBundleID: "com.test.me",
                                                myStoreID: nil, known: ["2"], runsHere: { _ in true })
        XCTAssertEqual(shown.map(\.id), ["other"])
    }

    func test_스토어_ID_로도_자기를_알아본다() {
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [app("me", store: "1"), app("other", store: "4")])
        let shown = LeeoFamilyStoreApps.arrange(catalog, listings: ["1": listing("나"), "4": listing("다른 앱")],
                                                myBundleID: "com.other.bundle", myStoreID: "1", known: [],
                                                runsHere: { _ in true })
        XCTAssertEqual(shown.map(\.id), ["other"])
    }

    func test_이_기기에서_받을_수_있는_앱이_앞에_선다() {
        let catalog = LeeoCrossPromoCatalog(providerToken: nil, apps: [
            app("mac", store: "1", platforms: [.mac]), app("a", store: "2"), app("b", store: "3"),
        ])
        let listings = ["1": listing("맥"), "2": listing("가"), "3": listing("나")]
        let shown = LeeoFamilyStoreApps.arrange(catalog, listings: listings, myBundleID: nil, myStoreID: nil,
                                                known: [], runsHere: { !$0.platforms.contains(.mac) })
        XCTAssertEqual(shown.map(\.id), ["a", "b", "mac"])
    }

    func test_여러_앱_조회_결과를_ID_로_읽는다() {
        let json = """
        {"resultCount":2,"results":[
          {"trackId":6813391278,"trackName":"걱정 주차장","artworkUrl512":"https://example.com/a.png"},
          {"trackId":1543660502,"trackName":"클립키보드"},
          {"trackId":1,"trackName":""}
        ]}
        """
        let all = LeeoCrossPromoListing.parseAll(Data(json.utf8))
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all["6813391278"]?.name, "걱정 주차장")
        XCTAssertEqual(all["6813391278"]?.iconURL?.absoluteString, "https://example.com/a.png")
        XCTAssertNil(all["1543660502"]?.iconURL)
    }
}
#endif
