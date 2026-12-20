import CloudKit
import XCTest
@testable import LeeoKit

final class LeeoVaultTests: XCTestCase {
    private var tmp: URL!
    private var docs: URL { tmp.appendingPathComponent("home/Documents") }
    private var support: URL { tmp.appendingPathComponent("home/Support") }
    private var group: URL { tmp.appendingPathComponent("group") }
    private let suite = "test.leeovault.\(UUID().uuidString)"
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("vault-\(UUID().uuidString)")
        for d in [docs, support, group.appendingPathComponent("Library/Caches")] {
            try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: tmp)
    }

    private func makeStore(version: String = "1.0 (1)") -> LeeoVaultStore {
        LeeoVaultStore(
            base: tmp.appendingPathComponent("vault"),
            roots: [LeeoVaultRoot(key: "home/Documents", url: docs),
                    LeeoVaultRoot(key: "home/Application Support", url: support),
                    LeeoVaultRoot(key: "group/g", url: group, excluded: LeeoVault.groupExcluded)],
            groups: ["g"], defaults: [(suite, defaults)], appVersion: version, device: "Test")
    }

    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

    func testUnsandboxedMacAppBacksUpOnlyItsOwnFolder() {
        let roots = LeeoVault.homeRoots(documents: docs, support: support, appID: "com.test.app", sandboxed: false)
        XCTAssertEqual(roots.map(\.url), [support.appendingPathComponent("com.test.app", isDirectory: true)],
                       "샌드박스 없는 맥 앱은 사용자 문서 전체를 뜨지도, 복원 때 지우지도 않는다")
        let sandboxed = LeeoVault.homeRoots(documents: docs, support: support, appID: "com.test.app", sandboxed: true)
        XCTAssertEqual(sandboxed.map(\.key), ["home/Documents", "home/Application Support"])
    }

    func testFailedSnapshotLeavesNothingBehind() throws {
        let store = makeStore()
        let locked = docs.appendingPathComponent("locked.json")
        try write("x", locked)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: locked.path) }
        XCTAssertThrowsError(try store.take(.daily))
        let left = (try? FileManager.default.contentsOfDirectory(atPath: store.snapshotsDir.path)) ?? []
        XCTAssertEqual(left, [], "도중에 실패한 반쪽짜리가 쌓이지 않는다")
    }

    func testSnapshotThenRestoreBringsBackFilesAndDefaults() throws {
        let store = makeStore()
        try write("기록 1", docs.appendingPathComponent("notes.json"))
        try write("db", support.appendingPathComponent("default.store"))
        try write("widget", group.appendingPathComponent("shared.json"))
        defaults.set("값", forKey: "memo")
        let snap = try store.take(.manual)

        // 기록이 깨지고, 새 파일이 생기고, 설정이 바뀌었다
        try write("깨짐", docs.appendingPathComponent("notes.json"))
        try write("새것", docs.appendingPathComponent("extra.json"))
        try FileManager.default.removeItem(at: support.appendingPathComponent("default.store"))
        defaults.set("다른 값", forKey: "memo")

        try store.restore(snap)
        XCTAssertEqual(read(docs.appendingPathComponent("notes.json")), "기록 1")
        XCTAssertNil(read(docs.appendingPathComponent("extra.json")), "백업 뒤에 생긴 파일은 사라진다")
        XCTAssertEqual(read(support.appendingPathComponent("default.store")), "db")
        XCTAssertEqual(read(group.appendingPathComponent("shared.json")), "widget")
        XCTAssertEqual(defaults.string(forKey: "memo"), "값")
    }

    func testExcludedFoldersAreNeitherCopiedNorCleared() throws {
        let store = makeStore()
        try write("cache", group.appendingPathComponent("Library/Caches/c.bin"))
        let snap = try store.take(.manual)
        let copied = store.directory(of: snap).appendingPathComponent("data/group/g/Library/Caches/c.bin")
        XCTAssertFalse(FileManager.default.fileExists(atPath: copied.path))
        try store.restore(snap)
        XCTAssertEqual(read(group.appendingPathComponent("Library/Caches/c.bin")), "cache", "캐시는 건드리지 않는다")
    }

    /// 앱 그룹 폴더에는 앱이 읽지 못하는 iOS 표식 파일이 있다. 그것 때문에 백업이 통째로 실패했다.
    func testSystemMarkerInGroupFolderDoesNotStopBackupOrRestore() throws {
        let store = makeStore()
        let marker = group.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        try write("system", marker)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: marker.path)
        try write("widget", group.appendingPathComponent("shared.json"))

        let snap = try store.take(.manual)
        try write("깨짐", group.appendingPathComponent("shared.json"))
        try store.restore(snap)

        XCTAssertEqual(read(group.appendingPathComponent("shared.json")), "widget")
        XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path), "복원이 시스템 파일을 지우지 않는다")
    }

    func testPendingRestoreKeepsBeforeRestoreCopy() throws {
        let store = makeStore()
        try write("옛 기록", docs.appendingPathComponent("a.txt"))
        let old = try store.take(.daily)
        try write("새 기록", docs.appendingPathComponent("a.txt"))
        try store.stageRestore(old)
        XCTAssertEqual(store.pendingRestoreID, old.id)

        XCTAssertTrue(store.applyPendingRestore())
        XCTAssertNil(store.pendingRestoreID)
        XCTAssertEqual(read(docs.appendingPathComponent("a.txt")), "옛 기록")

        // 복원도 되돌릴 수 있다
        let before = try XCTUnwrap(store.snapshots().first { $0.reason == .beforeRestore })
        try store.restore(before)
        XCTAssertEqual(read(docs.appendingPathComponent("a.txt")), "새 기록")
    }

    func testArchiveRoundTripKeepsContentAndOriginalDate() throws {
        let store = makeStore()
        try write("기록", docs.appendingPathComponent("sub/a.txt"))
        defaults.set(42, forKey: "n")
        let snap = try store.take(.manual)
        let file = tmp.appendingPathComponent("x.leeobackup")
        try store.archive(snap, to: file)

        try FileManager.default.removeItem(at: docs.appendingPathComponent("sub"))
        defaults.removeObject(forKey: "n")
        let imported = try store.unarchive(file, as: .imported)
        XCTAssertEqual(imported.reason, .imported)
        XCTAssertEqual(imported.createdAt.timeIntervalSince1970, snap.createdAt.timeIntervalSince1970, accuracy: 1)
        try store.restore(imported)
        XCTAssertEqual(read(docs.appendingPathComponent("sub/a.txt")), "기록")
        XCTAssertEqual(defaults.integer(forKey: "n"), 42)
    }

    func testGarbageFileIsRejected() throws {
        let store = makeStore()
        let file = tmp.appendingPathComponent("bad.leeobackup")
        try write("not an archive", file)
        XCTAssertThrowsError(try store.unarchive(file, as: .imported))
        XCTAssertTrue(store.snapshots().isEmpty)
    }

    func testRetentionKeepsNewestPerReason() throws {
        let store = makeStore()
        for i in 0..<6 {
            try store.take(.daily, now: Date(timeIntervalSince1970: TimeInterval(1_000_000 + i * 100_000)))
        }
        try store.take(.update)
        let dailies = store.snapshots().filter { $0.reason == .daily }
        XCTAssertEqual(dailies.count, LeeoVaultStore.keep[.daily])
        XCTAssertEqual(store.snapshots().filter { $0.reason == .update }.count, 1, "다른 종류는 밀어내지 않는다")
    }

    func testFolderMissingAtSnapshotIsClearedOnRestore() throws {
        try FileManager.default.removeItem(at: support)
        let store = makeStore()
        let snap = try store.take(.manual)
        try write("나중에 생김", support.appendingPathComponent("x"))
        try store.restore(snap)
        XCTAssertNil(read(support.appendingPathComponent("x")))
    }

    // MARK: iCloud 칸 고르기

    private func day(_ n: Int) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + Double(n) * 86_400) }

    /// 한 설치가 `days` 동안 날마다 한 벌씩 올린다. 자리가 없으면 올리지 않는다.
    private func upload(_ days: ClosedRange<Int>, to cloud: inout [LeeoVaultSlot], mine: inout [Date]) {
        for d in days {
            guard let slot = LeeoVault.slotToWrite(cloud, mine: mine) else { continue }
            cloud.removeAll { $0.index == slot }
            cloud.append(LeeoVaultSlot(index: slot, createdAt: day(d)))
            mine.append(day(d))
        }
    }

    /// 새로 깐 기기의 빈 백업이 사흘이면 옛 폰의 백업을 모두 밀어냈다.
    func testFreshInstallNeverPushesOutOlderBackups() {
        let old = (0..<3).map { LeeoVaultSlot(index: $0, createdAt: day($0)) }
        var cloud = old
        var mine: [Date] = []
        upload(100...130, to: &cloud, mine: &mine)
        for backup in old { XCTAssertTrue(cloud.contains(backup), "묻기 전에는 옛 백업이 남아야 한다") }
        XCTAssertTrue(cloud.contains { $0.createdAt == day(130) }, "새 기기의 기록도 날마다 올라간다")
    }

    func testOneInstallRotatesThreeSlots() {
        var cloud: [LeeoVaultSlot] = []
        var mine: [Date] = []
        upload(0...9, to: &cloud, mine: &mine)
        XCTAssertEqual(Set(cloud.map(\.createdAt)), [day(7), day(8), day(9)])
    }

    /// 두 기기가 날마다 번갈아 올려도 서로의 마지막 백업을 지우지 않고, 하나를 안 쓰게 된 뒤에도 남는다.
    func testTwoDevicesKeepEachOthersBackups() {
        var cloud: [LeeoVaultSlot] = []
        var phone: [Date] = [], pad: [Date] = []
        upload(0...5, to: &cloud, mine: &phone)
        upload(6...40, to: &cloud, mine: &pad)
        XCTAssertTrue(cloud.contains { $0.createdAt == day(5) })
        XCTAssertTrue(cloud.contains { $0.createdAt == day(40) })
        XCTAssertLessThanOrEqual(cloud.count, LeeoVault.slots)
    }

    /// 칸이 모두 남의 것이면 올리지 않는다. 사용자가 하나를 지우면 다시 올라간다.
    func testFullOfOthersWaitsForTheUser() {
        var cloud = (0..<LeeoVault.slots).map { LeeoVaultSlot(index: $0, createdAt: day($0)) }
        XCTAssertNil(LeeoVault.slotToWrite(cloud, mine: []))
        cloud.removeAll { $0.index == 2 }
        XCTAssertEqual(LeeoVault.slotToWrite(cloud, mine: []), 2)
    }

    /// 이미 쓰던 사람: v3.92.2 까지 올린 것은 이 기기 금고에 같은 날짜로 남은 것으로 알아본다.
    /// 새 폰에서 옛 판을 하루 쓰다 올린 사람의 옛 백업 둘은 남의 것으로 남는다.
    func testEarlierUploadsAreRecognizedWithoutLosingOlderPhone() throws {
        let store = makeStore()
        try store.take(.daily, now: day(50))
        try Data(#"{"cloudEnabled":true,"lastUpload":0,"lastVersion":"1.0 (1)"}"#.utf8)
            .write(to: tmp.appendingPathComponent("vault/state.json"))   // 옛 판이 적은 모양
        store.adoptEarlierUploads()
        let mine = try XCTUnwrap(store.state().uploaded)
        XCTAssertEqual(store.state().lastVersion, "1.0 (1)")

        let held = [LeeoVaultSlot(index: 0, createdAt: day(50)),
                    LeeoVaultSlot(index: 1, createdAt: day(10)), LeeoVaultSlot(index: 2, createdAt: day(11))]
        XCTAssertEqual(LeeoVault.slotToWrite(held, mine: mine), 0, "내가 올린 칸만 덮는다")
    }

    /// 받아 온 옛 폰의 백업은 이 설치가 올린 것이 아니다.
    func testDownloadedBackupIsNotMine() throws {
        let store = makeStore()
        let snap = try store.take(.daily, now: day(1))
        let file = tmp.appendingPathComponent("x.leeobackup")
        try store.archive(snap, to: file)
        try FileManager.default.removeItem(at: store.directory(of: snap))
        _ = try store.unarchive(file, as: .cloud)
        store.adoptEarlierUploads()
        XCTAssertEqual(store.state().uploaded, [])
    }

    /// 읽지 못한 칸을 빈 칸으로 여기면 남의 백업을 덮는다.
    func testOnlyMissingRecordCountsAsEmptySlot() throws {
        XCTAssertNil(try LeeoVault.filled(.failure(CKError(.unknownItem))))
        XCTAssertThrowsError(try LeeoVault.filled(.failure(CKError(.networkFailure))))
    }
}
