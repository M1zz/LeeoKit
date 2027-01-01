import XCTest
@testable import LeeoKit

/// 앱이 화면 언어를 스스로 바꾸면 LeeoKit 문구도 그 언어로 나와야 한다.
final class LeeoDisplayLocaleTests: XCTestCase {
    private let key = "리뷰 남기기"

    override func tearDown() {
        LeeoAppLanguage.displayLocale = { nil }
        super.tearDown()
    }

    private func table(_ lang: String) throws -> String {
        let path = try XCTUnwrap(Bundle.module.path(forResource: lang, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path)).localizedString(forKey: key, value: "없음", table: nil)
    }

    func testTextFollowsDisplayLocale() throws {
        for (id, lang) in [("ko_KR", "ko"), ("en_US", "en"), ("ja_JP", "ja"), ("zh_Hans_CN", "zh-Hans"),
                           ("zh_Hant_TW", "zh-Hant"), ("pt_BR", "pt-BR"), ("nb_NO", "nb")] {
            LeeoAppLanguage.displayLocale = { Locale(identifier: id) }
            XCTAssertEqual(L(key, comment: ""), try table(lang), id)
        }
    }

    /// 고르자마자 바뀐다 — 한 번 정한 것이 바뀐 값을 그때그때 읽는다.
    func testChangesRightAway() throws {
        var chosen: Locale? = Locale(identifier: "en_US")
        LeeoAppLanguage.displayLocale = { chosen }
        XCTAssertEqual(L(key, comment: ""), try table("en"))
        chosen = Locale(identifier: "ko_KR")
        XCTAssertEqual(L(key, comment: ""), key)
    }

    /// 정하지 않은 앱은 예전과 같다.
    func testNilKeepsBundleLanguage() {
        XCTAssertEqual(L(key, comment: ""), NSLocalizedString(key, bundle: .module, comment: ""))
    }
}
