//
//  LeeoShareFavoriteTests.swift
//  LeeoKitTests
//
//  공유 확장이 묶인 앱에만 안내가 서고, 이름은 앱에서, 받는 것은 확장에서 읽는다.
//

import XCTest
@testable import LeeoKit

final class LeeoShareFavoriteTests: XCTestCase {

    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func write(_ info: [String: Any], to bundle: URL) throws {
        let contents = bundle.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
    }

    /// `extensions` 는 파일 이름 → (확장 종류, 보이는 이름, 받는 것).
    private func makeApp(_ extensions: [String: (point: String, name: String, rule: Any)]) throws -> Bundle {
        let app = root.appendingPathComponent("Fake.app")
        try write(["CFBundleIdentifier": "com.example.fake", "CFBundlePackageType": "APPL",
                   "CFBundleDisplayName": "인생맛집"], to: app)
        for (file, item) in extensions {
            try write(["CFBundleIdentifier": "com.example.fake.\(file)", "CFBundlePackageType": "XPC!",
                       "CFBundleDisplayName": item.name,
                       "NSExtension": ["NSExtensionPointIdentifier": item.point,
                                       "NSExtensionAttributes": ["NSExtensionActivationRule": item.rule]]],
                      to: app.appendingPathComponent("Contents/PlugIns/\(file).appex"))
        }
        return try XCTUnwrap(Bundle(url: app))
    }

    func test_이름은_확장이_아니라_앱의_것이고_받는_것은_확장에서_읽는다() throws {
        let app = try makeApp([
            "AWidget": ("com.apple.widgetkit-extension", "위젯", [String: Any]()),
            "Share": ("com.apple.share-services", "맛집 담기", ["NSExtensionActivationSupportsText": true])
        ])
        XCTAssertEqual(LeeoShareExtension.find(in: app), LeeoShareExtension(name: "인생맛집", acceptsText: true))
    }

    func test_그림만_받는_확장() throws {
        let app = try makeApp(["Share": ("com.apple.share-services", "장표", ["NSExtensionActivationSupportsImageWithMaxCount": 100])])
        XCTAssertEqual(LeeoShareExtension.find(in: app)?.acceptsText, false)
    }

    func test_공유_확장이_없으면_줄도_없다() throws {
        XCTAssertNil(LeeoShareExtension.find(in: try makeApp([:])))
        let action = try makeApp(["Action": ("com.apple.ui-services", "동작", [String: Any]())])
        XCTAssertNil(LeeoShareExtension.find(in: action))
    }
}
