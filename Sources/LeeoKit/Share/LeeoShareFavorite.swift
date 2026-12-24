//
//  LeeoShareFavorite.swift
//  LeeoKit
//
//  다른 앱에서 '공유' 를 눌렀을 때 이 앱을 앱 줄 맨 앞에 두는 법.
//
//  공유 확장이 있어도 새로 깐 앱은 앱 줄의 끝이나 '더 보기' 안에 묻혀 있어, 있는 줄도 모르고 지나간다.
//  순서는 사용자만 바꿀 수 있다 — 여는 주소도 API 도 없다. 그래서 길을 보여 주고, 공유 창을 바로 열어 그 자리에서 하게 한다.
//
//  앱에 공유 확장(com.apple.share-services)이 묶여 있으면 `LeeoSupportSection` 에 줄이 저절로 선다.
//  지원 칸을 직접 그리는 앱은 설정에 한 줄:
//      LeeoShareFavoriteRow()
//
//  ⚠️ 단추 이름(더 보기 · 편집 · 즐겨찾기 · 완료)은 iOS 공유 창이 언어마다 쓰는 말 그대로 번역 표에 적었다.
//

import SwiftUI

// MARK: - 앱에 묶인 공유 확장

public struct LeeoShareExtension: Equatable, Sendable {
    /// 공유 창에 보이는 이름. 확장에 따로 붙인 이름이 있어도 공유 창은 앱 이름을 쓴다.
    public let name: String
    /// 글을 받는가. 아니면 그림을 받는 것으로 보고 그림을 건넨다.
    public let acceptsText: Bool

    /// 이 앱의 공유 확장. 없으면 nil.
    public static let current = find(in: .main)

    static func find(in bundle: Bundle) -> LeeoShareExtension? {
        guard let folder = bundle.builtInPlugInsURL,
              let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName")
                          ?? bundle.object(forInfoDictionaryKey: "CFBundleName")) as? String, !name.isEmpty,
              let items = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return nil }
        return items.filter { $0.pathExtension == "appex" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .lazy.compactMap { Bundle(url: $0).flatMap { read($0, name: name) } }.first
    }

    private static func read(_ appex: Bundle, name: String) -> LeeoShareExtension? {
        guard let point = appex.object(forInfoDictionaryKey: "NSExtension") as? [String: Any],
              point["NSExtensionPointIdentifier"] as? String == "com.apple.share-services"
        else { return nil }
        let rule = (point["NSExtensionAttributes"] as? [String: Any])?["NSExtensionActivationRule"]
        let text = (rule as? [String: Any])?["NSExtensionActivationSupportsText"] as? Bool
        return LeeoShareExtension(name: name, acceptsText: text ?? false)
    }
}

// MARK: - 문구

public enum LeeoShareFavoriteText {
    /// 설정 행 이름.
    public static var entry: String { L("공유 창 맨 앞에 두기", comment: "Share favorite: settings entry. Put this app first in the system share sheet") }
}

#if os(iOS)

// MARK: - 설정 행

/// 공유 확장이 있는 앱에만 서는 줄. 누르면 `LeeoShareFavoriteView`.
public struct LeeoShareFavoriteRow: View {
    public init() {}

    public var body: some View {
        // 맥(Catalyst · 맥에서 도는 아이폰 앱)은 공유 창이 달라 이 길이 맞지 않는다. 둘 다 isMacCatalystApp 이다.
        if let target = LeeoShareExtension.current, !ProcessInfo.processInfo.isMacCatalystApp {
            NavigationLink(destination: LeeoShareFavoriteView(target)) {
                Label(LeeoShareFavoriteText.entry, systemImage: "square.and.arrow.up.on.square")
            }
        }
    }
}

// MARK: - 화면

public struct LeeoShareFavoriteView: View {
    @Environment(\.leeoStyle) private var theme
    private let target: LeeoShareExtension

    public init(_ target: LeeoShareExtension) { self.target = target }

    private var steps: [String] {
        [L("공유 창에서 앱 줄을 끝까지 넘겨 ‘더 보기’를 눌러요.", comment: "Share favorite: step 1. 'More' must match the iOS share sheet"),
         L("위쪽의 ‘편집’을 눌러요.", comment: "Share favorite: step 2. 'Edit' must match the iOS share sheet"),
         String(format: L("%@ 옆의 더하기를 눌러 ‘즐겨찾기’에 넣어요.", comment: "Share favorite: step 3. %@ = app name. 'Favorites' must match the iOS share sheet"), target.name),
         L("손잡이를 끌어 ‘즐겨찾기’ 맨 위로 올리고 ✓(완료)를 눌러요.", comment: "Share favorite: step 4. 'Favorites' and 'Done' must match the iOS share sheet; iOS 26+ shows only the checkmark")]
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(String(format: L("다른 앱에서 공유할 때 %@ 아이콘이 앱 줄 맨 앞에 오게 할 수 있어요. 한 번만 해 두면 어디서 공유하든 그대로예요.",
                                      comment: "Share favorite: explanation at the top. %@ = app name"), target.name))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        if index > 0 { Divider().padding(.leading, 52) }
                        row(index + 1, step)
                    }
                }
                .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.surface))

                tryIt
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(theme.accent)
                    .frame(maxWidth: .infinity)

                Text(L("AirDrop은 늘 맨 앞에 있어서, 바로 그 다음 자리가 돼요.", comment: "Share favorite: footnote. AirDrop is always first"))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(LeeoShareFavoriteText.entry)
    }

    private func row(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: "\(number).circle.fill")
                .font(.title3)
                .foregroundStyle(theme.accent)
                .frame(width: 24)
                .accessibilityLabel("\(number)")
            Text(text)
                .font(.body)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// 공유 창을 연다. 이 앱의 확장이 받는 것을 건네야 목록에 이 앱이 보인다.
    @ViewBuilder
    private var tryIt: some View {
        if target.acceptsText {
            ShareLink(item: target.name) { tryItLabel }
        } else {
            let picture = Image(systemName: "photo")
            ShareLink(item: picture, preview: SharePreview(target.name, image: picture)) { tryItLabel }
        }
    }

    private var tryItLabel: some View {
        Label(L("공유 창 열기", comment: "Share favorite: button that opens the share sheet"), systemImage: "square.and.arrow.up")
            .font(.body.weight(.semibold))
    }
}
#endif
