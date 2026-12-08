//
//  LeeoIntentGapTests.swift
//  LeeoKitTests
//
//  Siri · 단축어 빈틈 경고: 앱을 열기만 함 · 말에 고를 칸 없음 · 값을 돌려주는 인텐트 없음.
//  메타데이터 모양은 실제 빌드의 `extract.actionsdata` 를 줄인 것이다.
//

import XCTest
@testable import LeeoKit

final class LeeoIntentGapTests: XCTestCase {

    /// `actions` 항목 하나. 실제 빌드처럼 돌려주지 않는 인텐트에는 outputType 칸이 없다.
    private func action(open: Bool, protocols: [String] = [], output: [String: Any]? = nil) -> [String: Any] {
        var a: [String: Any] = ["openAppWhenRun": open, "systemProtocols": protocols, "outputFlags": output == nil ? 0 : 4]
        a["outputType"] = output
        return a
    }

    private func shortcut(_ id: String, _ phrases: [String]) -> [String: Any] {
        ["actionIdentifier": id, "phraseTemplates": phrases.map { ["alternatives": [], "key": $0] }]
    }

    private let returnsString: [String: Any] = ["primitive": ["wrapper": ["typeIdentifier": 0]]]

    private func codes(_ root: [String: Any]) -> [String] {
        let issues = LeeoPreflight.intentGapIssues(metadata: root)
        XCTAssertTrue(issues.allSatisfy { $0.severity == .warning }, "배포를 막지 않도록 경고만 낸다")
        return issues.map(\.code)
    }

    func test_앱을_열기만_하고_고를_칸도_값도_없으면_셋_다_경고한다() {
        // 달빛 오락실 · 스티키 리모컨 모양 — 단축어가 모두 openAppWhenRun.
        let root: [String: Any] = [
            "actions": ["HostRoomIntent": action(open: true), "BrowseRoomsIntent": action(open: true)],
            "autoShortcuts": [shortcut("HostRoomIntent", ["${applicationName}에서 방 만들기"]),
                              shortcut("BrowseRoomsIntent", ["${applicationName} 방 찾아 줘"])]
        ]
        XCTAssertEqual(codes(root), ["intents.openOnly", "intents.noParameterPhrase", "intents.noReturnValue"])
    }

    func test_OpenIntent_는_openAppWhenRun_이_없어도_앱을_여는_것으로_본다() {
        let root: [String: Any] = [
            "actions": ["OpenNoteIntent": ["systemProtocols": ["com.apple.link.systemProtocol.OpenEntity"],
                                           "outputFlags": 0]],
            "autoShortcuts": [shortcut("OpenNoteIntent", ["Open ${note} in ${applicationName}"])]
        ]
        XCTAssertEqual(codes(root), ["intents.openOnly", "intents.noReturnValue"])
    }

    func test_뒤에서_일하고_고를_칸과_값이_있으면_조용하다() {
        // 이어생각 모양 — 열기 하나, 뒤에서 기록 · 값 돌려주기, 매개변수 문장.
        let root: [String: Any] = [
            "actions": [
                "DumpThoughtIntent": action(open: false, output: returnsString),
                "OpenThoughtIntent": action(open: true, protocols: ["com.apple.link.systemProtocol.OpenEntity"])
            ],
            "autoShortcuts": [shortcut("DumpThoughtIntent", ["Drop a thought in ${applicationName}"]),
                              shortcut("OpenThoughtIntent", ["Continue ${target} in ${applicationName}"])]
        ]
        XCTAssertEqual(codes(root), [])
    }

    func test_단축어_밖의_인텐트가_값을_돌려줘도_된다() {
        let root: [String: Any] = [
            "actions": ["CheckIntent": action(open: false), "NextIntent": action(open: false, output: returnsString)],
            "autoShortcuts": [shortcut("CheckIntent", ["Check ${item} in ${applicationName}"])]
        ]
        XCTAssertEqual(codes(root), [])
    }

    func test_판단할_칸이_없으면_경고하지_않는다() {
        // openAppWhenRun · outputFlags 칸이 없는 기록이거나, 단축어의 인텐트를 찾지 못하면 건너뛴다.
        let root: [String: Any] = [
            "actions": ["OldIntent": [String: Any]()],
            "autoShortcuts": [shortcut("OldIntent", ["Check ${item} in ${applicationName}"]),
                              shortcut("MissingIntent", ["${applicationName} today"])]
        ]
        XCTAssertEqual(codes(root), [])
    }

    func test_단축어가_없으면_빈틈도_보지_않는다() {
        XCTAssertEqual(codes(["actions": ["A": action(open: true)], "autoShortcuts": []]), [])
        XCTAssertEqual(codes([:]), [])
    }

    func test_매개변수_자리를_가린다() {
        XCTAssertFalse(LeeoPreflight.hasParameterPlaceholder("${applicationName} remaining leave"))
        XCTAssertFalse(LeeoPreflight.hasParameterPlaceholder("Start ${applicationName}"))
        XCTAssertFalse(LeeoPreflight.hasParameterPlaceholder("Broken ${applicationName"))
        XCTAssertTrue(LeeoPreflight.hasParameterPlaceholder("Play ${sound} on ${applicationName}"))
        XCTAssertTrue(LeeoPreflight.hasParameterPlaceholder("${applicationName}로 ${recipe} 타이머 시작"))
    }
}
