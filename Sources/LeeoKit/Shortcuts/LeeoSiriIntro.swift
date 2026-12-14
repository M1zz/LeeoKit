//
//  LeeoSiriIntro.swift
//  LeeoKit
//
//  Siri 에게 할 말을 알려 주는 카드 — 화면 아래에 한 번. 있는 줄 알아야 쓴다.
//
//  - 처음 켤 때는 앱의 온보딩이 먼저다. 두 번째 실행부터 띄운다.
//  - 본 적 없는 단축어가 있을 때만 뜬다. 업데이트로 새 단축어가 생기면 그것을 골라 다시 한 번.
//  - 다른 카드 · 질문과 겹치지 않는다(`LeeoPromptStage`). 자리가 없으면 다음 실행으로 미룬다.
//  - `.leeoCelebrations` 가 함께 붙인다. 그것을 안 쓰는 앱은 `.leeoSiriIntro(appName:)`.
//

import SwiftUI

/// 언제 띄우고 무엇을 고르는지 — 화면과 떨어져 시험할 수 있다.
enum LeeoSiriIntro {
    static let seenKey = "leeo.siriIntro.seen"
    /// 카드에 보일 말의 수. 다 보려면 '모두 보기'.
    static let phraseLimit = 2

    /// 아직 소개하지 않은 단축어. 앱이 정한 순서 그대로.
    static func unseen(_ shortcuts: [LeeoAppShortcut], seen: Set<String>) -> [LeeoAppShortcut] {
        shortcuts.filter { !seen.contains($0.id) }
    }

    /// 첫 실행(온보딩)에는 띄우지 않는다.
    static func shouldShow(launchCount: Int, unseen: [LeeoAppShortcut]) -> Bool {
        launchCount > 1 && !unseen.isEmpty
    }

    static func seen(in defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: seenKey) ?? [])
    }

    static func markSeen(_ shortcuts: [LeeoAppShortcut], in defaults: UserDefaults) {
        let all = seen(in: defaults).union(shortcuts.map(\.id))
        defaults.set(all.sorted(), forKey: seenKey)
    }
}

#if !os(watchOS)
public extension View {
    /// Siri 에게 할 말을 아래쪽 카드로 한 번 알린다. `.leeoCelebrations` 를 쓰면 저절로 붙는다.
    /// - Parameter appName: 화면용 이름이 번들에 없을 때만 쓴다(보통 `Spec.displayName`).
    func leeoSiriIntro(appName: String) -> some View { modifier(LeeoSiriIntroHost(appName: appName)) }
}

struct LeeoSiriIntroHost: ViewModifier {
    let appName: String
    @State private var phrases: [String] = []
    @State private var showingAll = false

    /// Siri 가 알아듣는 이름은 지금 언어의 홈 화면 이름이다.
    private var spokenName: String { LeeoAppDisplayName.resolve(fallback: appName) }

    func body(content: Content) -> some View {
        content
            .overlay {
                if !phrases.isEmpty {
                    LeeoPromptScrim(onDismiss: { phrases = [] }) {
                        LeeoSiriIntroCard(phrases: phrases,
                                          onShowAll: { phrases = []; openAllAfterClose() },
                                          onClose: { phrases = [] })
                    }
                    .leeoPromptTransition()
                }
            }
            .animation(LeeoPromptAnimation.present, value: phrases)
            .sheet(isPresented: $showingAll) {
                NavigationStack {
                    LeeoShortcutsView(appName: spokenName)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(L("완료", comment: "Siri intro: close the shortcuts list sheet")) { showingAll = false }
                            }
                        }
                }
            }
            .task { await check() }
            .onChange(of: phrases) { _, now in if now.isEmpty { LeeoPromptStage.shared.end("siriIntro") } }
    }

    /// 카드가 걷힌 뒤에 목록 시트를 올린다 — 둘이 겹쳐 뜨지 않게.
    private func openAllAfterClose() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            showingAll = true
        }
    }

    @MainActor
    private func check() async {
        let defaults = UserDefaults.standard
        let fresh = LeeoSiriIntro.unseen(LeeoShortcuts.current, seen: LeeoSiriIntro.seen(in: defaults))
        guard LeeoSiriIntro.shouldShow(launchCount: LeeoEngagement.shared.launchCount, unseen: fresh) else { return }
        // 축하 · 새 버전 카드가 먼저 뜰 틈을 준다.
        try? await Task.sleep(for: .seconds(8))
        for _ in 0..<30 where LeeoCelebration.shared.current != nil {
            try? await Task.sleep(for: .seconds(1))
        }
        let lines = fresh.compactMap { LeeoShortcuts.phrase($0, appName: spokenName) }
            .prefix(LeeoSiriIntro.phraseLimit)
        guard !lines.isEmpty else { return }
        // 다른 것이 떠 있으면 이번엔 넘긴다 — 아직 안 보였으니 다음 실행에 다시 뜬다.
        guard LeeoPromptStage.shared.begin("siriIntro", .notice) else { return }
        LeeoSiriIntro.markSeen(LeeoShortcuts.current, in: defaults)
        phrases = Array(lines)
    }
}

struct LeeoSiriIntroCard: View {
    let phrases: [String]
    let onShowAll: () -> Void
    let onClose: () -> Void

    var body: some View {
        LeeoPromptCard(
            title: L("Siri에게 이렇게 말해 보세요", comment: "Siri intro card: title above example phrases"),
            message: L("앱을 열지 않아도 돼요. 단축어 앱에서도 쓸 수 있어요.",
                       comment: "Siri intro card: one line under the phrases"),
            primary: L("모두 보기", comment: "Siri intro card: button that opens the full list of Siri phrases"),
            primaryAction: onShowAll,
            secondary: L("닫기", comment: "Close"),
            secondaryAction: onClose
        ) {
            LeeoPromptAppIcon()
        } rows: {
            ForEach(phrases, id: \.self) { phrase in
                LeeoPromptRow(symbol: "waveform", text: "“\(phrase)”")
            }
        }
    }
}
#endif
