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

    /// 손대지 않으면 이만큼 뒤에 걷힌다. 문장을 읽을 틈을 둔다.
    private static let visibleFor: Duration = .seconds(20)

    /// Siri 가 알아듣는 이름은 지금 언어의 홈 화면 이름이다.
    private var spokenName: String { LeeoAppDisplayName.resolve(fallback: appName) }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if !phrases.isEmpty {
                    LeeoSiriIntroCard(phrases: phrases,
                                      onShowAll: { showingAll = true; phrases = [] },
                                      onClose: { phrases = [] })
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.4), value: phrases)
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
        let shown = Array(lines)
        phrases = shown
        try? await Task.sleep(for: Self.visibleFor)
        if phrases == shown { phrases = [] }
    }
}

struct LeeoSiriIntroCard: View {
    let phrases: [String]
    let onShowAll: () -> Void
    let onClose: () -> Void
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            LeeoSaleAppIcon(size: 44)
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Siri에게 이렇게 말해 보세요", comment: "Siri intro card: title above example phrases"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.text)
                ForEach(phrases, id: \.self) { phrase in
                    Text("“\(phrase)”")
                        .font(.footnote)
                        .foregroundStyle(theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(L("앱을 열지 않아도 돼요. 단축어 앱에서도 쓸 수 있어요.",
                       comment: "Siri intro card: one line under the phrases"))
                    .font(.caption)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onShowAll) {
                    Text(L("모두 보기", comment: "Siri intro card: button that opens the full list of Siri phrases"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(theme.accent))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.textMuted)
                    .frame(width: 44, height: 44, alignment: .topTrailing)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("닫기", comment: "Sale banner: close button accessibility label"))
        }
        .padding(14)
        .frame(maxWidth: 520)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.regularMaterial))
        .shadow(color: .black.opacity(0.15), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
    }
}
#endif
