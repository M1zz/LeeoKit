//
//  LeeoUpdateBanner.swift
//  LeeoKit
//
//  새 버전 안내 - **팝업으로 띄우지 않는다.** 가운데 카드는 작은 X 를 찾아 눌러야 해서 쓰는 흐름을 끊었다
//  (사용자, 2026-12-15: Siri 안내와 같은 경험으로). 그래서 설정의 한 줄(`LeeoUpdateRow`)에서만 알린다:
//  - 스토어에 새 버전이 있으면 "새 버전이 나왔어요" 와 [업데이트]
//  - 방금 업데이트했으면 "버전 X에서 좋아진 점" 에 파란 점, 누르면 좋아진 점(`LeeoWhatsNewView`)
//  `LeeoSupportSection` 이 "버전" 줄 위에 저절로 단다. 앱이 할 일은 없다.
//
//  `.leeoUpdateBanner()` 는 이제 화면에 아무것도 띄우지 않는다. 열 때마다 버전을 적고(업데이트 알아보기)
//  스토어 글을 미리 받아 두는 일만 한다. `.leeoCelebrations` 가 함께 붙인다.
//

import SwiftUI

#if !os(watchOS)
public extension View {
    /// 열 때마다 버전을 적고 스토어 글을 미리 받아 둔다. 화면에는 아무것도 띄우지 않는다 - 안내는 설정의 한 줄에서.
    /// `.leeoCelebrations` 를 쓰면 저절로 붙는다.
    func leeoUpdateBanner() -> some View { modifier(LeeoUpdateHost()) }
}

struct LeeoUpdateHost: ViewModifier {
    func body(content: Content) -> some View {
        content.task {
            LeeoUpdate.noteLaunch(installed: LeeoUpdate.installedVersion)
            _ = await LeeoUpdate.latest()
        }
    }
}

// MARK: - 설정의 한 줄

/// 설정의 "버전" 위 한 줄. 알릴 것이 없으면(스토어 글이 없거나 아직 못 읽음) 자리를 차지하지 않는다.
struct LeeoUpdateRow: View {
    @State private var release: LeeoStoreRelease?
    @State private var pending: LeeoStoreRelease?
    @State private var isFresh = false

    var body: some View {
        Group {
            if let pending {
                // 새 버전 - 줄 전체가 [업데이트]. 따로 작은 단추를 찾을 필요가 없다.
                NavigationLink(destination: LeeoWhatsNewView(release: pending, isPending: true, onSeen: { load() })) {
                    HStack {
                        Label(LeeoUpdateText.newVersion, systemImage: "arrow.down.circle")
                        Spacer(minLength: 8)
                        Text(LeeoUpdateText.update)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.accentColor))
                    }
                }
            } else if let release, !release.notes.isEmpty {
                NavigationLink(destination: LeeoWhatsNewView(release: release, isPending: false, onSeen: { load() })) {
                    HStack {
                        Label(LeeoUpdateText.whatsNew(release.version), systemImage: "sparkles")
                        if isFresh {
                            Spacer(minLength: 8)
                            Circle().fill(Color.accentColor).frame(width: 10, height: 10)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .accessibilityValue(isFresh ? LeeoUpdateText.justUpdated : "")
            }
        }
        .task { load(); _ = await LeeoUpdate.latest(); load() }
    }

    @MainActor
    private func load() {
        let installed = LeeoUpdate.installedVersion
        let cached = LeeoUpdate.cached
        pending = LeeoUpdate.available(release: cached, installed: installed,
                                       osVersion: ProcessInfo.processInfo.operatingSystemVersion)
        // 좋아진 점은 지금 깔린 버전의 글일 때만 - 옛 글을 새 버전 것처럼 보이지 않게.
        if let cached, let installed, !LeeoUpdate.isNewer(cached.version, than: installed),
           !LeeoUpdate.isNewer(installed, than: cached.version) {
            release = cached
            isFresh = LeeoUpdate.justUpdated(release: cached, installed: installed) != nil
        } else {
            release = nil
            isFresh = false
        }
    }
}

/// 좋아진 점 - 글을 큰 글씨로 읽고, 새 버전이면 화면 아래 넓은 [업데이트] 로.
struct LeeoWhatsNewView: View {
    let release: LeeoStoreRelease
    let isPending: Bool
    var onSeen: () -> Void = {}
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                ForEach(Array(release.notes.enumerated()), id: \.offset) { _, line in
                    Label {
                        Text(line).font(.body)
                    } icon: {
                        Image(systemName: "sparkles").foregroundStyle(Color.accentColor)
                    }
                }
            } header: {
                Text(LeeoUpdateText.versionLine(release))
                    .font(.body)
            }
            if isPending {
                Section {
                    Button {
                        openURL(release.url)
                    } label: {
                        Text(LeeoUpdateText.update)
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
        }
        .navigationTitle(isPending ? LeeoUpdateText.newVersion : LeeoUpdateText.justUpdated)
        .onAppear {
            // 한 번 연 버전은 파란 점을 지운다.
            if !isPending { LeeoUpdate.markShown(release.version) }
            onSeen()
        }
    }
}

enum LeeoUpdateText {
    static var newVersion: String { L("새 버전이 나왔어요", comment: "Update card: title when a newer app version is on the App Store") }
    static var justUpdated: String { L("업데이트했어요", comment: "Update card: title on the first launch after the app was updated") }
    static var update: String { L("업데이트", comment: "Update card: button that opens the App Store page to update") }
    static func whatsNew(_ version: String) -> String {
        String(format: L("버전 %@에서 좋아진 점", comment: "Update card: small heading above the release notes. %@ = version such as 1.0.6"), version)
    }
    static func versionLine(_ release: LeeoStoreRelease) -> String {
        release.notes.isEmpty
            ? String(format: L("버전 %@", comment: "Update card: version line when there are no release notes. %@ = version"), release.version)
            : whatsNew(release.version)
    }
}
#endif
