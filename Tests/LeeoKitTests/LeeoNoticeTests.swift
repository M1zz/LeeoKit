import XCTest
@testable import LeeoKit

final class LeeoNoticeTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func notice(_ id: String, start: TimeInterval, end: TimeInterval? = nil) -> LeeoNotice {
        LeeoNotice(id: id, title: "제목 \(id)", body: "본문",
                   start: now.addingTimeInterval(start), end: end.map { now.addingTimeInterval($0) })
    }

    // MARK: 대상

    func testReadsAllAppsBoardAndOwnBoard() {
        XCTAssertEqual(LeeoNoticeBoard.recordNames(appIdentifier: "com.leeo.sunflower"),
                       ["notices-all", "notices-com.leeo.sunflower"])
        XCTAssertEqual(LeeoNoticeBoard.recordNames(appIdentifier: nil), ["notices-all"])
        XCTAssertEqual(LeeoNoticeBoard.recordNames(appIdentifier: ""), ["notices-all"])
    }

    // MARK: 기간

    func testOnlyActiveNoticesArePicked() {
        let future = notice("future", start: 3600)
        let ended = notice("ended", start: -7200, end: -3600)
        let endsNow = notice("endsNow", start: -7200, end: 0)
        XCTAssertNil(LeeoNoticePolicy.pick([future, ended, endsNow], seen: [], now: now))

        let open = notice("open", start: -60)
        XCTAssertEqual(LeeoNoticePolicy.pick([future, ended, open], seen: [], now: now)?.id, "open")
    }

    func testStartsExactlyNow() {
        XCTAssertEqual(LeeoNoticePolicy.pick([notice("a", start: 0)], seen: [], now: now)?.id, "a")
    }

    // MARK: 본 것 · 여럿

    func testSeenNoticeIsNotShownAgain() {
        let a = notice("a", start: -60)
        XCTAssertNil(LeeoNoticePolicy.pick([a], seen: ["a"], now: now))
    }

    func testLatestStartWinsThenOlderOneNext() {
        let older = notice("older", start: -7200)
        let newer = notice("newer", start: -60)
        XCTAssertEqual(LeeoNoticePolicy.pick([older, newer], seen: [], now: now)?.id, "newer")
        XCTAssertEqual(LeeoNoticePolicy.pick([older, newer], seen: ["newer"], now: now)?.id, "older")
    }

    // MARK: 언어

    func testLanguageFallback() {
        var n = notice("a", start: -60)
        n.translations = ["en": .init(title: "Hello", body: "B"), "zh-Hans": .init(title: "你好", body: "B")]
        XCTAssertEqual(n.text(for: ["zh-Hans-KR"]).title, "你好")
        XCTAssertEqual(n.text(for: ["de-DE", "en-US"]).title, "Hello")
        XCTAssertEqual(n.text(for: ["de-DE"]).title, "Hello")   // 없는 언어 → 영어
        n.translations = nil
        XCTAssertEqual(n.text(for: ["de-DE"]).title, "제목 a")    // 번역이 없으면 기본 글
    }

    // MARK: 링크 · 기록

    func testOnlyWebLinksOpen() {
        var n = notice("a", start: 0)
        n.link = "https://leeo.app/notice"
        XCTAssertNotNil(n.linkURL)
        n.link = "javascript:alert(1)"
        XCTAssertNil(n.linkURL)
        n.link = nil
        XCTAssertNil(n.linkURL)
    }

    func testBoardRoundTripAndBrokenItemsAreSkipped() {
        let a = notice("a", start: -60, end: 3600)
        XCTAssertEqual(LeeoNoticeBoard.decode(LeeoNoticeBoard.encode([a])), [a])

        let mixed = #"[{"id":"x"}, {"id":"b","title":"T","body":"B","start":"2027-01-15T08:00:00Z","extra":1}]"#
        XCTAssertEqual(LeeoNoticeBoard.decode(mixed).map(\.id), ["b"])
        XCTAssertEqual(LeeoNoticeBoard.decode("not json"), [])
        XCTAssertEqual(LeeoNoticeBoard.decode(nil), [])
    }

    func testRefreshThrottle() {
        XCTAssertTrue(LeeoNoticePolicy.isDue(lastFetch: nil, now: now))
        XCTAssertFalse(LeeoNoticePolicy.isDue(lastFetch: now.addingTimeInterval(-600), now: now))
        XCTAssertTrue(LeeoNoticePolicy.isDue(lastFetch: now.addingTimeInterval(-3600), now: now))
    }
}
