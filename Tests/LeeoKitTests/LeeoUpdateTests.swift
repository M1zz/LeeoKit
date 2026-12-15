import XCTest
@testable import LeeoKit

@MainActor
final class LeeoUpdateTests: XCTestCase {
    private let os = OperatingSystemVersion(majorVersion: 17, minorVersion: 4, patchVersion: 0)

    private func release(_ v: String, min: String? = "16.0") -> LeeoStoreRelease {
        LeeoStoreRelease(version: v, notes: ["알림이 더 정확해졌습니다"], url: URL(string: "https://apps.apple.com/app/id1")!, minimumOS: min)
    }

    func testVersionCompare() {
        XCTAssertTrue(LeeoUpdate.isNewer("1.10.0", than: "1.9.2"))
        XCTAssertTrue(LeeoUpdate.isNewer("1.0.1", than: "1.0"))
        XCTAssertFalse(LeeoUpdate.isNewer("1.0", than: "1.0.0"))
        XCTAssertFalse(LeeoUpdate.isNewer("1.0.5", than: "1.0.6"))
    }

    func testOnlyNewerAndInstallable() {
        let d = UserDefaults(suiteName: "LeeoUpdateTests.\(UUID().uuidString)")!
        XCTAssertNil(LeeoUpdate.pending(release: release("1.0.5"), installed: "1.0.5", osVersion: os, defaults: d))
        XCTAssertNil(LeeoUpdate.pending(release: release("1.0.6", min: "18.0"), installed: "1.0.5", osVersion: os, defaults: d))
        XCTAssertNotNil(LeeoUpdate.pending(release: release("1.0.6"), installed: "1.0.5", osVersion: os, defaults: d))
    }

    func testOncePerVersion() {
        let d = UserDefaults(suiteName: "LeeoUpdateTests.\(UUID().uuidString)")!
        LeeoUpdate.markShown("1.0.6", defaults: d)
        XCTAssertNil(LeeoUpdate.pending(release: release("1.0.6"), installed: "1.0.5", osVersion: os, defaults: d))
        XCTAssertNotNil(LeeoUpdate.pending(release: release("1.0.7"), installed: "1.0.5", osVersion: os, defaults: d))
    }

    /// 설정 줄은 팝업이 아니라서 한 번 봤어도 업데이트할 때까지 남는다.
    func test설정_줄의_새_버전은_업데이트할_때까지_남는다() {
        let d = UserDefaults(suiteName: "leeo.update.row.\(UUID())")!
        LeeoUpdate.markShown("1.0.6", defaults: d)
        XCTAssertNotNil(LeeoUpdate.available(release: release("1.0.6"), installed: "1.0.5", osVersion: os))
        XCTAssertNil(LeeoUpdate.available(release: release("1.0.6"), installed: "1.0.6", osVersion: os))
        XCTAssertNil(LeeoUpdate.available(release: release("1.0.6", min: "18.0"), installed: "1.0.5", osVersion: os))
    }

    func testJustUpdatedOncePerVersion() {
        let d = UserDefaults(suiteName: "LeeoUpdateTests.\(UUID().uuidString)")!
        // 처음 깐 기기는 업데이트가 아니다.
        LeeoUpdate.noteLaunch(installed: "1.0.5", defaults: d)
        XCTAssertNil(LeeoUpdate.justUpdated(release: release("1.0.5"), installed: "1.0.5", defaults: d))
        // 1.0.6 으로 올라와 열면 그 버전의 좋아진 점을 한 번.
        LeeoUpdate.noteLaunch(installed: "1.0.6", defaults: d)
        XCTAssertNil(LeeoUpdate.justUpdated(release: release("1.0.5"), installed: "1.0.6", defaults: d), "스토어 글이 옛 버전 것이면 띄우지 않는다")
        XCTAssertNotNil(LeeoUpdate.justUpdated(release: release("1.0.6"), installed: "1.0.6", defaults: d))
        LeeoUpdate.markShown("1.0.6", defaults: d)
        XCTAssertNil(LeeoUpdate.justUpdated(release: release("1.0.6"), installed: "1.0.6", defaults: d))
        // 다시 열어도(같은 버전) 업데이트로 치지 않는다 — 적어 둔 것이 남아도 이미 보였다.
        LeeoUpdate.noteLaunch(installed: "1.0.6", defaults: d)
        XCTAssertNil(LeeoUpdate.justUpdated(release: release("1.0.6"), installed: "1.0.6", defaults: d))
    }

    func testJustUpdatedNeedsNotes() {
        let d = UserDefaults(suiteName: "LeeoUpdateTests.\(UUID().uuidString)")!
        LeeoUpdate.noteLaunch(installed: "1.0", defaults: d)
        LeeoUpdate.noteLaunch(installed: "1.1", defaults: d)
        let empty = LeeoStoreRelease(version: "1.1", notes: [], url: URL(string: "https://apps.apple.com/app/id1")!, minimumOS: nil)
        XCTAssertNil(LeeoUpdate.justUpdated(release: empty, installed: "1.1", defaults: d))
        XCTAssertNotNil(LeeoUpdate.justUpdated(release: release("1.1.0"), installed: "1.1", defaults: d), "1.1 과 1.1.0 은 같은 버전")
    }

    func testParseLookup() throws {
        let json = #"{"resultCount":1,"results":[{"version":"2.1.0","trackViewUrl":"https://apps.apple.com/kr/app/id9","minimumOsVersion":"17.0","releaseNotes":"- 위젯이 빨라졌어요\n\n• 다크 모드를 고쳤어요"}]}"#
        let r = try XCTUnwrap(LeeoStoreRelease.parse(Data(json.utf8)))
        XCTAssertEqual(r.version, "2.1.0")
        XCTAssertEqual(r.notes, ["위젯이 빨라졌어요", "다크 모드를 고쳤어요"])
        XCTAssertNil(LeeoStoreRelease.parse(Data(#"{"resultCount":0,"results":[]}"#.utf8)))
    }
}
