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
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: notice)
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
    @Environment(\.leeoStyle) private var theme

    private var text: LeeoNotice.Text { notice.text(for: Locale.preferredLanguages) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 12) {
                Label(L("개발자 알림", comment: "Notice card: small heading above a notice the developer wrote"),
                      systemImage: "megaphone.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(theme.accent)
                Text(text.title)
                    .font(.title3.bold())
                    .foregroundStyle(theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                ScrollView {
                    Text(text.body)
                        .font(.body)
                        .foregroundStyle(theme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 280)
                .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 8) {
                    if let url = notice.linkURL {
                        button(L("자세히 보기", comment: "Notice card: button that opens the link attached to the notice"),
                               filled: true) { onLink(url) }
                        button(L("닫기", comment: "Close"), filled: false, action: onClose)
                    } else {
                        button(L("확인", comment: "Notice card: button that closes the notice after reading"),
                               filled: true, action: onClose)
                    }
                }
                .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: 380)
            .background(RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous).fill(theme.surface))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear {
            AccessibilityNotification.Announcement(text.title).post()
        }
    }

    private func button(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(filled ? Color.white : theme.textMuted)
                .frame(maxWidth: .infinity, minHeight: filled ? 48 : 36)
                .background {
                    if filled {
                        RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.accent)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
