//
//  LeeoTranslationAuditTests.swift
//  LeeoKitTests
//
//  번역 빈칸 · 서식 어긋남을 사전 점검이 잡는다.
//

import XCTest
@testable import LeeoKit

final class LeeoTranslationAuditTests: XCTestCase {

    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func makeApp(_ strings: [String: [String: String]]) throws -> Bundle {
        let app = root.appendingPathComponent("Fake.app")
        let resources = app.appendingPathComponent("Contents/Resources")
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": "com.example.fake", "CFBundlePackageType": "APPL",
                                   "CFBundleDevelopmentRegion": "en"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        for (lang, table) in strings {
            let lproj = resources.appendingPathComponent("\(lang).lproj")
            try FileManager.default.createDirectory(at: lproj, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: table, format: .binary, options: 0)
                .write(to: lproj.appendingPathComponent("Localizable.strings"))
        }
        return try XCTUnwrap(Bundle(url: app))
    }

    func test_다_옮겼으면_조용하다() throws {
        let bundle = try makeApp([
            "en": ["Visits": "Visits", "%lld of %lld": "%lld of %lld"],
            "ko": ["Visits": "방문", "%lld of %lld": "%2$lld개 중 %1$lld개"],
        ])
        XCTAssertTrue(LeeoTranslationAudit.issues(in: bundle).isEmpty)
    }

    func test_빠진_줄을_잡고_지역판과_글자없는_줄은_넘긴다() throws {
        let bundle = try makeApp([
            "en": ["Visits": "Visits", "Map": "Map", "%lld": "%lld"],
            "en-GB": [:],
            "ja": ["Visits": "訪問"],
        ])
        XCTAssertEqual(LeeoTranslationAudit.gaps(in: bundle), [.init(language: "ja", missing: ["Map"])])
        XCTAssertEqual(LeeoTranslationAudit.issues(in: bundle).map(\.code), ["translation.gaps"])
    }

    func test_한국어_키로_쓴_앱은_한국어_빈칸을_보지_않는다() throws {
        let bundle = try makeApp([
            "en": ["가벼운 불꽃": "Light flame", "방문": "Visits"],
            "ko": ["방문": "방문"],
            "ja": ["가벼운 불꽃": "軽い炎"],
        ])
        XCTAssertEqual(LeeoTranslationAudit.gaps(in: bundle), [.init(language: "ja", missing: ["방문"])])
    }

    func test_서식_칸이_다르면_오류() throws {
        let bundle = try makeApp([
            "en": ["%lld of %lld": "%lld of %lld", "Hi %@": "Hi %@"],
            "de": ["%lld of %lld": "%lld von 5", "Hi %@": "Hallo %@"],
        ])
        XCTAssertEqual(LeeoTranslationAudit.formatMismatches(in: bundle), [.init(language: "de", key: "%lld of %lld")])
        XCTAssertEqual(LeeoTranslationAudit.issues(in: bundle).first?.code, "translation.format")
    }

    func test_서식_칸_읽기() {
        XCTAssertEqual(LeeoTranslationAudit.specifiers("%2$@ — %1$ld%%"), ["int", "@"])
        XCTAssertEqual(LeeoTranslationAudit.specifiers("%lld · %@ · %.1f"), ["int", "@", "float"])
        XCTAssertEqual(LeeoTranslationAudit.specifiers("100%"), [])
        // "%p" 는 한국어 "퍼센트포인트"(0.04%p)로 흔히 쓴다 — 앱 문구에 포인터 서식은 없다.
        XCTAssertEqual(LeeoTranslationAudit.specifiers("0.04%p 올랐어요"), [])
        // 글 속 퍼센트 — 뒤에 빈칸이 오면 칸이 아니다 (달빛 "60% of the way" 가 오류로 잡혔다)
        XCTAssertEqual(LeeoTranslationAudit.specifiers("about 60% of the way out"), [])
        XCTAssertEqual(LeeoTranslationAudit.specifiers("etwa 60 % des Weges"), [])
        XCTAssertEqual(LeeoTranslationAudit.specifiers("%lld% of %@"), ["int", "@"])
    }
}
