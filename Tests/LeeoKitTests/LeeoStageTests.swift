//
//  LeeoStageTests.swift
//
//  3D 연출 — 시간 곡선, 띄울지 말지, 그리고 장면이 실제로 그려지는지.
//  `LEEO_STAGE_SHOTS=<폴더>` 를 주면 장면별 그림을 그 폴더에 PNG 로 남긴다(눈으로 볼 때).
//

import XCTest
@testable import LeeoKit
#if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
import SceneKit
import ImageIO
import UniformTypeIdentifiers
#endif

final class LeeoStageTests: XCTestCase {

    func testCurvesStayInRangeAndHitTheirEnds() {
        typealias M = LeeoStageMath
        XCTAssertEqual(M.P(1, 2, 4), 0)
        XCTAssertEqual(M.P(3, 2, 4), 0.5)
        XCTAssertEqual(M.P(9, 2, 4), 1)
        for curve in [M.sm, M.out] {
            XCTAssertEqual(curve(0), 0, accuracy: 0.0001)
            XCTAssertEqual(curve(1), 1, accuracy: 0.0001)
            XCTAssertGreaterThan(curve(0.6), curve(0.4))
        }
        XCTAssertEqual(M.spr(-1, 9, 5), 0)
        XCTAssertEqual(M.spr(0, 9, 5), 1)
        XCTAssertLessThan(abs(M.spr(3, 9, 5)), 0.001)
    }

    func testRandomIsTheSameEveryRun() {
        var a = LeeoStageRandom(), b = LeeoStageRandom()
        let first = (0..<20).map { _ in a.next(0, 10) }
        XCTAssertEqual(first, (0..<20).map { _ in b.next(0, 10) })
        XCTAssertTrue(first.allSatisfy { $0 >= 0 && $0 <= 10 })
        XCTAssertGreaterThan(Set(first).count, 15)
    }

    @MainActor func testPlaysOnlyWhenSwitchedOnAndMotionAllowed() {
        // 기본은 꺼짐 — LeeoKit 을 올리는 것만으로 화면이 바뀌지 않는다.
        XCTAssertFalse(LeeoStageSwitch.isOn)
        for scene in LeeoStageScene.allCases { XCTAssertFalse(LeeoStagePolicy.plays(scene, reduceMotion: false)) }
        defer { LeeoStageSwitch.isOn = false }
        LeeoStageSwitch.isOn = true
        for scene in LeeoStageScene.allCases { XCTAssertFalse(LeeoStagePolicy.plays(scene, reduceMotion: true)) }
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        for scene in LeeoStageScene.allCases { XCTAssertTrue(LeeoStagePolicy.plays(scene, reduceMotion: false)) }
        // 고른 장면만 켜진다 — 나머지는 예전 화면 그대로.
        LeeoStageSwitch.scenes = [.tipThanks, .gradeUp, .betaWelcome]
        XCTAssertFalse(LeeoStageSwitch.isOn)
        XCTAssertTrue(LeeoStagePolicy.plays(.tipThanks, reduceMotion: false))
        XCTAssertFalse(LeeoStagePolicy.plays(.celebrate, reduceMotion: false))
        XCTAssertFalse(LeeoStagePolicy.plays(.roadmap, reduceMotion: false))
        #endif
    }

    func testLongTextWrapsAndEndsWithEllipsis() {
        let long = String(repeating: "보내 주신 의견 잘 읽었어요. ", count: 30)
        let lines = LeeoStageArt.wrap(long, size: 76, width: 780, maxLines: 6)
        XCTAssertEqual(lines.count, 6)
        XCTAssertTrue(lines[5].hasSuffix("…"))
        XCTAssertEqual(LeeoStageArt.wrap("고맙습니다.", size: 76, width: 780, maxLines: 6), ["고맙습니다."])
    }

    func testRoadmapFilmPlaysOncePerPlan() {
        let items = [LeeoRoadmapItem(id: "a", status: .building, title: "가"), LeeoRoadmapItem(id: "b", status: .planned, title: "나"),
                     LeeoRoadmapItem(id: "c", status: .shipped("1.0"), title: "다")]
        let signature = LeeoRoadmapFilm.signature(items)
        XCTAssertTrue(LeeoRoadmapFilm.shouldPlay(signature: signature, seen: nil))
        XCTAssertFalse(LeeoRoadmapFilm.shouldPlay(signature: signature, seen: signature))
        // 나온 것만 바뀌면 다시 틀지 않는다. 만들 것이 바뀌면 다시 튼다.
        XCTAssertEqual(signature, LeeoRoadmapFilm.signature(Array(items.prefix(2))))
        XCTAssertNotEqual(signature, LeeoRoadmapFilm.signature(items + [LeeoRoadmapItem(id: "d", status: .planned, title: "라")]))
        XCTAssertFalse(LeeoRoadmapFilm.shouldPlay(signature: LeeoRoadmapFilm.signature([]), seen: nil))
        XCTAssertEqual(LeeoRoadmapFilm.frames(items).map(\.title), ["가", "나"])
    }

    func testShakeEndsWhereItStarted() {
        XCTAssertEqual(LeeoShakeEffect.offset(0), 0, accuracy: 0.001)
        XCTAssertEqual(LeeoShakeEffect.offset(1), 0, accuracy: 0.001)
        XCTAssertGreaterThan(abs(LeeoShakeEffect.offset(1.0 / 12)), 5)
        // 갈수록 잦아든다.
        XCTAssertGreaterThan(abs(LeeoShakeEffect.offset(1.0 / 12)), abs(LeeoShakeEffect.offset(9.0 / 12)))
    }

    func testRubberBandResistsAndNeverPassesItsLimit() {
        XCTAssertEqual(LeeoRubber.stretch(0, limit: 90), 0)
        XCTAssertLessThan(LeeoRubber.stretch(100, limit: 90), 100)
        XCTAssertGreaterThan(LeeoRubber.stretch(200, limit: 90), LeeoRubber.stretch(100, limit: 90))
        XCTAssertLessThan(LeeoRubber.stretch(100_000, limit: 90), 90)
        XCTAssertEqual(LeeoRubber.stretch(-150, limit: 90), -LeeoRubber.stretch(150, limit: 90))
    }

    #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
    func testEverySceneDraws() throws {
        let kinds: [(String, LeeoStageKind, [Float])] = [
            ("celebrate", .celebrate(app: "클립키보드", tier: "Pro", grade: .gold), [0.9, 1.3, 1.5, 1.9, 3.2]),
            ("reply", .reply(lines: ["안녕하세요,", "보내 주신 의견 잘 읽었어요.", "말씀하신 폴더 기능은", "다음 업데이트에 넣을게요.", "고맙습니다."]), [1.0, 1.9, 2.4, 3.3, 4.8]),
            ("send", .send(lines: ["단축어를 폴더로 묶을 수", "있으면 좋겠어요.", "잘 쓰고 있습니다!"]), [0.5, 1.2, 1.9, 2.3, 3.0, 3.8]),
            ("gift", .gift(app: "클립키보드", tier: "Pro", grade: .gold), [0.7, 1.4, 2.0, 2.3, 2.9, 4.3]),
            ("roadmap", .roadmap(title: "앞으로 만들 기능", frames: [
                LeeoStageFilmFrame(label: "만들고 있어요", title: "동영상 단축어"),
                LeeoStageFilmFrame(label: "만들고 있어요", title: "치면 떠오르는 단축어"),
                LeeoStageFilmFrame(label: "다음에 만들어요", title: "자동 고침과 낱말 추천")]), [0.9, 1.6, 2.2, 3.0, 3.4]),
            ("tip", .tip(credits: .thanks), [0.8, 1.6, 2.6, 4.2, 5.7, 6.4]),
            ("gradeUp", .gradeUp(app: "클립키보드", fromTier: "Plus", from: .silver, tier: "Pro", to: .gold), [0.5, 1.2, 1.68, 1.72, 2.5, 2.8, 3.1, 4.2]),
            ("beta", .beta(app: "클립키보드", title: "베타 테스터", stub: "v2026.53.1"), [0.8, 1.5, 2.0, 2.2, 2.6, 3.4])
        ]
        let folder = ProcessInfo.processInfo.environment["LEEO_STAGE_SHOTS"].map { URL(fileURLWithPath: $0) }
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal 이 없는 기기") }
        for (name, kind, times) in kinds {
            let stage = LeeoStage(kind)
            let renderer = SCNRenderer(device: device, options: nil)
            renderer.scene = stage.scene
            renderer.pointOfView = stage.cam
            for t in times {
                stage.idle = max(0, t - kind.duration + 1.2)
                stage.draw(t)
                XCTAssertFalse(stage.cam.simdPosition.z.isNaN, "\(name) \(t)")
                guard let folder else { continue }
                #if canImport(AppKit)
                let shot = renderer.snapshot(atTime: 0, with: CGSize(width: 390, height: 844), antialiasingMode: .multisampling4X)
                guard let cg = shot.cgImage(forProposedRect: nil, context: nil, hints: nil) else { XCTFail("그림 없음"); continue }
                let url = folder.appendingPathComponent("\(name)-\(String(format: "%.1f", t)).png")
                if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, cg, nil)
                    CGImageDestinationFinalize(dest)
                }
                #endif
            }
        }
    }
    #endif
}
