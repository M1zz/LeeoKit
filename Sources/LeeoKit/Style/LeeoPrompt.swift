//
//  LeeoPrompt.swift
//  LeeoKit
//
//  앱이 먼저 꺼내는 카드의 한 가지 꼴 — 공지 · 새 버전 · Siri 소개 · 앱 추천 · 베타 테스터 제안 · 축하 · 응원 부탁.
//
//  예전에는 카드마다 크기와 글씨가 달랐다(Siri 소개는 아래쪽 작은 카드에 footnote · caption,
//  축하는 가운데 큰 카드에 title). 이제 모두 가운데 카드 하나로:
//    · 바탕을 어둡게 깔고 가운데에 카드 — 바깥을 누르면 닫힌다. 저절로 걷히지 않는다(읽는 속도는 사람마다 다르다).
//    · 가운데 맞춤: 머리 그림 64pt → 머리말(.body 굵게, 강조색) → 제목(.title2 굵게) → 본문(.body)
//      → 줄(.body, 그림과 함께, 왼쪽 맞춤 덩어리)
//    · 버튼은 전체 폭: 주 버튼 50pt(채움), 보조 버튼 44pt(글자만).
//  한 번에 하나만 뜬다 — 띄우기 전에 `LeeoPromptStage` 에서 자리를 받는다(겹쳐 뜨지 않게).
//

#if !os(watchOS)
import SwiftUI

enum LeeoPromptMetrics {
    static let maxWidth: CGFloat = 380
    static let padding: CGFloat = 24
    static let iconSize: CGFloat = 64
    static let primaryHeight: CGFloat = 50
    static let secondaryHeight: CGFloat = 44
    static let scrim = 0.35
    /// 본문이 길면 이 높이에서 스크롤한다.
    static let messageMaxHeight: CGFloat = 280
    /// 이보다 긴 본문만 스크롤 칸에 넣는다.
    static let scrollAfterCharacters = 240
}

/// 어두운 바탕 + 가운데 카드 틀. 바깥을 누르면 `onDismiss`.
struct LeeoPromptScrim<Card: View>: View {
    let onDismiss: () -> Void
    @ViewBuilder let card: Card
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        ZStack {
            Color.black.opacity(LeeoPromptMetrics.scrim)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)
            card
                .padding(LeeoPromptMetrics.padding)
                .frame(maxWidth: LeeoPromptMetrics.maxWidth)
                .background(RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous).fill(theme.surface))
                .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
                .padding(24)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
        }
    }
}

/// 카드 안의 한 가지 꼴. 머리 그림 · 줄은 비워 둘 수 있다.
struct LeeoPromptCard<Icon: View, Rows: View>: View {
    var eyebrow: String? = nil
    var eyebrowSymbol: String? = nil
    let title: String
    var message: String? = nil
    var primary: String? = nil
    var primaryAction: () -> Void = {}
    var secondary: String? = nil
    var secondaryAction: () -> Void = {}
    /// 버튼보다 가벼운 글자 단추(더 읽기 등). 줄과 버튼 사이에 선다.
    var tertiary: String? = nil
    var tertiaryAction: () -> Void = {}
    @ViewBuilder var icon: Icon
    @ViewBuilder var rows: Rows
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        VStack(spacing: 14) {
            icon
            if let eyebrow {
                Group {
                    if let eyebrowSymbol { Label(eyebrow, systemImage: eyebrowSymbol) } else { Text(eyebrow) }
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accent)
            }
            Text(title)
                .font(.title2.bold())
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let message, !message.isEmpty {
                // 짧으면 그대로, 길면(개발자 공지 등) 정해진 높이에서 스크롤.
                if message.count > LeeoPromptMetrics.scrollAfterCharacters {
                    ScrollView { messageText(message) }
                        .frame(maxHeight: LeeoPromptMetrics.messageMaxHeight)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    messageText(message)
                }
            }
            // 줄은 왼쪽 맞춤 덩어리로 — 그림과 글이 줄마다 맞아야 읽힌다.
            VStack(alignment: .leading, spacing: 10) { rows }
                .frame(maxWidth: .infinity, alignment: .leading)
            if let tertiary {
                Button(action: tertiaryAction) {
                    Label(tertiary, systemImage: "arrow.up.forward")
                        .labelStyle(.titleAndIcon)
                        .font(.body)
                        .foregroundStyle(theme.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            if primary != nil || secondary != nil {
                VStack(spacing: 6) {
                    if let primary { LeeoPromptButton(title: primary, filled: true, action: primaryAction) }
                    if let secondary { LeeoPromptButton(title: secondary, filled: false, action: secondaryAction) }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .onAppear { AccessibilityNotification.Announcement(title).post() }
    }

    private func messageText(_ message: String) -> some View {
        Text(message)
            .font(.body)
            .foregroundStyle(theme.textMuted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 그림과 함께 쓰는 한 줄 — 카드 안 목록.
struct LeeoPromptRow: View {
    let symbol: String
    let text: String
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        Label {
            Text(text)
                .font(.body)
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(theme.accent)
        }
    }
}

struct LeeoPromptButton: View {
    let title: String
    let filled: Bool
    let action: () -> Void
    @Environment(\.leeoStyle) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .foregroundStyle(filled ? Color.white : theme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity,
                       minHeight: filled ? LeeoPromptMetrics.primaryHeight : LeeoPromptMetrics.secondaryHeight)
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

/// 이 앱의 아이콘 — 카드 머리 그림의 기본.
struct LeeoPromptAppIcon: View {
    var body: some View { LeeoSaleAppIcon(size: LeeoPromptMetrics.iconSize) }
}

extension LeeoPromptCard where Rows == EmptyView {
    init(eyebrow: String? = nil, eyebrowSymbol: String? = nil, title: String, message: String? = nil,
         primary: String? = nil, primaryAction: @escaping () -> Void = {},
         secondary: String? = nil, secondaryAction: @escaping () -> Void = {},
         @ViewBuilder icon: () -> Icon) {
        self.init(eyebrow: eyebrow, eyebrowSymbol: eyebrowSymbol, title: title, message: message,
                  primary: primary, primaryAction: primaryAction, secondary: secondary,
                  secondaryAction: secondaryAction, icon: icon, rows: { EmptyView() })
    }
}

/// 카드가 뜨고 걷히는 움직임 — 모든 카드가 같다.
extension View {
    func leeoPromptTransition() -> some View {
        transition(.opacity)
    }
}

enum LeeoPromptAnimation {
    static let present = Animation.easeOut(duration: 0.25)
}
#endif
