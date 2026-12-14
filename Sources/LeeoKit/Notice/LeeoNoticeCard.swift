//
//  LeeoNoticeCard.swift
//  LeeoKit
//
//  개발자 공지 카드 — 화면 가운데의 조용한 카드 한 장. `.leeoCelebrations` 가 함께 붙인다.
//

import SwiftUI

#if !os(watchOS)
struct LeeoNoticeHost: ViewModifier {
    @State private var notice: LeeoNotice?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .overlay {
                if let notice {
                    LeeoNoticeCard(notice: notice,
                                   onLink: { url in openURL(url); self.notice = nil },
                                   onClose: { self.notice = nil })
                        .leeoPromptTransition()
                }
            }
            .animation(LeeoPromptAnimation.present, value: notice)
            .task { await check(delay: .seconds(2)) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await check(delay: .zero) } }
            }
            .onChange(of: notice) { _, now in if now == nil { LeeoPromptStage.shared.end("notice") } }
    }

    @MainActor
    private func check(delay: Duration) async {
        // 처음 깐 실행은 온보딩 차례다.
        guard notice == nil, LeeoNotices.isConfigured, LeeoEngagement.shared.launchCount > 1 else { return }
        try? await Task.sleep(for: delay)
        guard notice == nil, let found = await LeeoNotices.next(),
              // 다른 것이 떠 있으면 이번엔 넘긴다 — 아직 안 봤으니 다음에 다시 뜬다.
              LeeoPromptStage.shared.begin("notice", .notice) else { return }
        LeeoNotices.markSeen(found.id)
        notice = found
    }
}

struct LeeoNoticeCard: View {
    let notice: LeeoNotice
    let onLink: (URL) -> Void
    let onClose: () -> Void

    private var text: LeeoNotice.Text { notice.text(for: Locale.preferredLanguages) }

    var body: some View {
        LeeoPromptScrim(onDismiss: onClose) {
            if let url = notice.linkURL {
                LeeoPromptCard(
                    eyebrow: L("개발자 알림", comment: "Notice card: small heading above a notice the developer wrote"),
                    eyebrowSymbol: "megaphone.fill",
                    title: text.title, message: text.body,
                    primary: L("자세히 보기", comment: "Notice card: button that opens the link attached to the notice"),
                    primaryAction: { onLink(url) },
                    secondary: L("닫기", comment: "Close"), secondaryAction: onClose
                ) { EmptyView() }
            } else {
                LeeoPromptCard(
                    eyebrow: L("개발자 알림", comment: "Notice card: small heading above a notice the developer wrote"),
                    eyebrowSymbol: "megaphone.fill",
                    title: text.title, message: text.body,
                    primary: L("확인", comment: "Notice card: button that closes the notice after reading"),
                    primaryAction: onClose
                ) { EmptyView() }
            }
        }
    }
}
#endif
