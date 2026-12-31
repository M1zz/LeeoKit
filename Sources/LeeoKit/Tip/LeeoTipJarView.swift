//
//  LeeoTipJarView.swift
//  LeeoKit
//
//  팁을 내는 화면. 무엇을 위한 돈인지(기능이 아니라 앱을 계속 다듬는 데) 먼저 말하고,
//  작은 것부터 큰 것까지 고르게 한다. 낸 뒤에는 같은 자리에서 고맙다고 말하고,
//  원하면 개발자에게 한 마디를 남길 수 있다(`LeeoTipNote` — 결제 전에는 묻지 않는다. 칸이 하나 늘면 망설인다).
//  틀은 페이월 · 선물과 같은 `LeeoPurchaseScaffold` 다: 단계 카드 → 고를 칸 → 떠 있는 응원하기 단추 → 아래 설명.
//  응원 단계(`LeeoSupporterLevel`)와 단계마다 받는 것을 늘 보여 주고, 연 보상(아이콘 · 한 표 · 베타)은 여기서 쓴다.
//
//  설정에서 한 줄:
//      if let tipJar = store.tipJar, tipJar.isAvailable {
//          NavigationLink(LeeoTipText.entry) { LeeoTipJarView<MyAppSpec>(tipJar: tipJar) }
//      }
//

import SwiftUI
#if canImport(StoreKit)
import StoreKit
#endif

// MARK: - 앱이 쓰는 문구

public enum LeeoTipText {
    /// 설정 첫 칸의 머리. 그 칸에는 요금제 · 개발자 응원하기 · 선물하기 가 이 순서로 선다.
    public static var planSection: String { L("요금제와 응원", comment: "Settings: first section header (plan, tip, gift)") }
    /// 설정 행 이름.
    public static var entry: String { L("개발자 응원하기", comment: "Tip jar: settings entry") }
    /// 설정 행 아래 한 줄.
    public static var entrySubtitle: String {
        L("기능은 그대로, 앱을 더 다듬는 데 쓰여요", comment: "Tip jar: settings entry subtitle")
    }
}

// MARK: - 한 마디

/// 응원한 뒤 개발자에게 남기는 한 마디. 피드백과 같은 길(CloudKit)로 가고, 종류만 `tip` 이라 허브에서 따로 보인다.
enum LeeoTipNote {
    /// CloudKit 레코드의 type — 바꾸지 않는다.
    static let type = "tip"
    static let maxLength = 500

    /// 보낼 글. 앞뒤 빈칸을 떼고 길이를 자른다. 비었으면 nil — 보내지 않는다.
    static func message(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(maxLength))
    }

    /// 글과 함께 가는 맥락 — 몇 번째 응원인지, 어느 단계인지. 받는 쪽(개발자)이 읽는 말이라 번역하지 않는다.
    static func contextLines(tipCount: Int, level: String?) -> [String] {
        ["응원: \(tipCount)번째"] + (level.map { ["단계: \($0)"] } ?? [])
    }
}

// MARK: - 고맙다는 그림

/// 응원 화면 맨 위의 그림 — 두 손이 하트를 받쳐 들고 반짝인다. "받았어요, 고마워요" 의 느낌.
struct LeeoThanksHeart: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var glow = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [color.opacity(0.28), color.opacity(0)], center: .center,
                                     startRadius: 8, endRadius: 70))
                .frame(width: 140, height: 140)
                .scaleEffect(glow ? 1.06 : 0.94)
            Image(systemName: "heart.fill")
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [.pink, color], startPoint: .topLeading, endPoint: .bottomTrailing))
                .offset(y: -10)
            Image(systemName: "hands.and.sparkles.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(color.opacity(0.85))
                .offset(y: 30)
            Image(systemName: "sparkle")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(LeeoSupporterBadge.gold)
                .offset(x: 36, y: -36)
                .opacity(glow ? 1 : 0.5)
            Image(systemName: "sparkle")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(LeeoSupporterBadge.gold)
                .offset(x: -38, y: -20)
                .opacity(glow ? 0.5 : 1)
        }
        .frame(height: 120)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

// MARK: - 화면

public struct LeeoTipJarView<Spec: LeeoAppSpec>: View {
    @ObservedObject private var tipJar: LeeoTipJar
    @Environment(\.leeoStyle) private var theme
    #if canImport(StoreKit)
    @Environment(\.purchase) private var purchaseAction
    #endif

    #if os(iOS)
    @State private var iconName: String? = UIApplication.shared.alternateIconName
    #endif

    /// 고른 칸(상품 id, 미리보기면 순번). 처음에는 가장 작은 칸.
    @State private var selectedID: String?

    /// 응원한 뒤 남기는 한 마디와, 보냈는지.
    @State private var note = ""
    @State private var noteSent = false

    /// 방금 낸 사람에게 엔딩 크레딧을 올리는 중.
    @State private var credits = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 미리보기 가격(작은 것부터). 있으면 상품을 기다리지 않고 이 값으로 칸을 그리며, 눌러도 결제하지 않는다.
    private let previewPrices: [String]?

    public init(tipJar: LeeoTipJar) {
        self.tipJar = tipJar
        self.previewPrices = nil
    }

    /// **결제하지 않는** 미리보기. 인앱 상품 심사 이미지 · SwiftUI 미리보기처럼 StoreKit 상품이 없는 곳에서
    /// 화면을 그대로 그린다. 칸은 주어진 가격을 보여 주기만 한다.
    public init(previewPrices: [String]) {
        self.tipJar = LeeoTipJar(config: LeeoTipJarConfig(productIDs: previewPrices.indices.map { "leeo.preview.tip.\($0)" }),
                                 defaults: UserDefaults(suiteName: "leeo.preview.tip") ?? .standard)
        self.previewPrices = previewPrices
    }

    public var body: some View {
        // 순서: 내 응원 단계 · 고맙다는 말 → 낼 칸 → (떠 있는) 응원하기 → 보상 · 고마운 사람들 · 작은 설명.
        // 제목은 두지 않는다. 들어온 줄 이름(개발자 응원하기)이 이미 말했다.
        LeeoPurchaseScaffold {
            // 단계 카드는 지금과 다음만. 낼 칸이 첫 화면에 보여야 한다.
            VStack(spacing: 20) {
                levelCard
                message
            }
            .padding(.horizontal, LeeoPurchaseScaffoldMetrics.margin)
        } options: {
            tiers
        } button: {
            tipButton
        } details: {
            VStack(spacing: 20) {
                if let error = tipJar.lastError {
                    Text(error)
                        .font(.body)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
                rewards
                if tipJar.hasTipped, let page = tipJar.config.thanksPage { thanksList(page) }
                Text(L("한 번만 결제돼요. 구독이 아니고, 열리는 기능도 없어요.",
                       comment: "Tip jar: footnote, one-time payment that unlocks nothing"))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
                Text(L("팁 · 구독 · 선물 · 앱 구매가 모두 쌓여요. 리이오의 모든 앱에서 낸 것을 합쳐요.",
                       comment: "Supporter: what counts toward the level. Tips, subscriptions, gifts and purchases across all of Leeo's apps"))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .multilineTextAlignment(.center)
            }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task {
            guard previewPrices == nil else { return }
            #if canImport(StoreKit)
            await tipJar.loadProducts()
            #endif
            await tipJar.syncSupporter(containerIdentifier: Spec.feedback.containerIdentifier)
        }
        .onDisappear { tipJar.justTipped = false }
        // 고맙다는 카드는 화면 위쪽에 조용히 선다. 결제 시트에서 돌아온 VoiceOver 사용자에게도 말해 준다.
        .onChange(of: tipJar.justTipped) { _, tipped in
            guard tipped else { return }
            // 한 번 더 응원했으면 한 마디 칸도 새로.
            note = ""
            noteSent = false
            AccessibilityNotification.Announcement(thanksTitle).post()
            // 크레딧은 이 화면 위에 올린다 — 설정이 시트면 루트의 축하는 그 뒤에 가려진다. 두 번 나오지 않게 루트 것은 내린다.
            if LeeoStagePolicy.plays(.tipThanks, reduceMotion: reduceMotion) {
                if LeeoCelebration.shared.current == .donated { LeeoCelebration.shared.dismiss() }
                credits = true
            }
        }
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        .overlay {
            if credits {
                LeeoStageScreen(kind: .tip(credits: .thanks), title: LeeoCelebrationMoment.donated.title,
                                lines: LeeoCelebrationMoment.donated.lines,
                                button: L("좋아요", comment: "Celebration: close button")) { credits = false }
            }
        }
        #endif
        .leeoStageHidesBarIfPlaying(credits)
    }

    // MARK: 부분

    /// 고맙다는 말. 방금 냈으면 개발자의 짧은 편지, 낸 적이 있으면 그 편지를 조용히, 처음이면 왜 응원이 힘이 되는지.
    @ViewBuilder
    private var message: some View {
        if tipJar.justTipped {
            thanks
        } else {
            Text(tipJar.hasTipped
                 ? L("혼자 만드는 앱이라 보내 주신 응원을 하나하나 다 보고 있어요. 다음 업데이트로 꼭 보답할게요.",
                     comment: "Tip jar: short letter from the developer right after tipping")
                 : LeeoSupportWords.why)
                .font(.body)
                .foregroundStyle(theme.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
        }
    }

    private var thanksTitle: String { L("고마워요! 큰 힘이 돼요.", comment: "Tip jar: thank-you title right after tipping") }

    private var thanks: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
            Text(thanksTitle)
                .font(.headline)
                .foregroundStyle(theme.text)
            Text(String(format: L("지금까지 %d번 응원해 주셨어요.", comment: "Tip jar: how many times this person has tipped"),
                        tipJar.tipCount))
                .font(.body)
                .foregroundStyle(theme.textMuted)
            // 개발자의 짧은 편지
            Text(L("혼자 만드는 앱이라 보내 주신 응원을 하나하나 다 보고 있어요. 다음 업데이트로 꼭 보답할게요.",
                   comment: "Tip jar: short letter from the developer right after tipping"))
                .font(.body)
                .foregroundStyle(theme.text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Text(L("— 만든 사람 드림", comment: "Tip jar: signature under the developer's letter"))
                .font(.body.italic())
                .foregroundStyle(theme.textMuted)
            }
            .accessibilityElement(children: .combine)
            noteBox
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous)
            .fill(theme.accent.opacity(0.12)))
    }

    /// 개발자에게 한 마디 — 안 적어도 된다. 적으면 보내기 단추가 나오고, 보내면 받았다는 한 줄로 바뀐다.
    @ViewBuilder
    private var noteBox: some View {
        if noteSent {
            Label(L("한 마디 잘 받았어요. 꼭 읽을게요.", comment: "Tip jar: confirmation after sending a note to the developer"),
                  systemImage: "checkmark.circle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.accent)
                .padding(.top, 10)
        } else {
            VStack(spacing: 10) {
                TextField(L("개발자에게 한 마디 남기기", comment: "Tip jar: placeholder of the optional note to the developer, shown after tipping"),
                          text: $note, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.body)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: theme.radiusSm, style: .continuous).fill(theme.surface))
                    .onChange(of: note) { _, new in
                        if new.count > LeeoTipNote.maxLength { note = String(new.prefix(LeeoTipNote.maxLength)) }
                    }
                if LeeoTipNote.message(note) != nil {
                    Button(action: sendNote) {
                        pill(L("보내기", comment: "Send button"), filled: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 10)
        }
    }

    private func sendNote() {
        guard let message = LeeoTipNote.message(note), !noteSent else { return }
        let lines = LeeoTipNote.contextLines(tipCount: tipJar.tipCount, level: tipJar.level?.title)
        // 보내기는 기다리지 않는다 — 못 가면(오프라인 · iCloud 없음) 그 한 마디는 놓친다. 고마운 자리에서 오류를 띄우지 않는다.
        Task.detached {
            do {
                try await LeeoFeedbackService(spec: Spec.self).submit(
                    type: LeeoTipNote.type, message: message,
                    deviceInfo: LeeoFeedbackService.composeDeviceInfo(base: LeeoFeedbackService.baseDeviceInfo(),
                                                                      extra: lines))
            } catch {
                print("⚠️ [LeeoTipJarView.sendNote] 한 마디를 보내지 못했습니다: \(error)")
            }
        }
        withAnimation { noteSent = true }
        AccessibilityNotification.Announcement(L("한 마디 잘 받았어요. 꼭 읽을게요.", comment: "Tip jar: confirmation after sending a note to the developer")).post()
    }

    /// '고마운 사람들' — 응원한 사람이 앱 소개 페이지에 이름을 올릴 수 있다고 알려 준다.
    /// 이름은 메일로 받아 개발자가 주문 번호로 확인한 뒤 손으로 올린다(서버 없음). 그래서 버튼은 메일 쓰기다.
    private func thanksList(_ page: URL) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(L("고마운 사람들에 이름 올리기", comment: "Tip jar: thank-you list card title"),
                  systemImage: "person.2.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.text)
            Text(L("앱 소개 페이지의 '고마운 사람들'에 이름을 올려 드려요. 올리고 싶은 이름과 App Store 영수증 메일의 주문 번호(Order ID)를 보내 주세요.",
                   comment: "Tip jar: thank-you list card explanation"))
                .font(.body)
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { thanksButtons(page) }
                VStack(alignment: .leading, spacing: 10) { thanksButtons(page) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.surface))
    }

    @ViewBuilder
    private func thanksButtons(_ page: URL) -> some View {
        if let mail = mail(subject: L("[고마운 사람들] %@", comment: "Tip jar: thank-you list mail subject. %@ = app name"),
                           body: L("올리고 싶은 이름:\n주문 번호(Order ID):\n",
                                   comment: "Tip jar: thank-you list mail body with two blanks to fill in")) {
            Link(destination: mail) {
                pill(L("이름 보내기", comment: "Tip jar: button that opens a mail to send the name for the thank-you list"), filled: true)
            }
        }
        Link(destination: page) {
            pill(L("고마운 사람들 보기", comment: "Tip jar: button that opens the thank-you list on the app's web page"), filled: false)
        }
    }

    private func pill(_ title: String, filled: Bool) -> some View {
        Text(title)
            .font(.body.weight(.semibold))
            .foregroundStyle(filled ? Color.white : theme.accent)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Capsule().fill(filled ? theme.accent : Color.clear))
            .overlay(Capsule().stroke(theme.accent, lineWidth: filled ? 0 : 1.5))
    }

    /// 개발자에게 가는 메일. `subject` 의 %@ 에 앱 이름이 들어간다.
    private func mail(subject: String, body: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = Spec.developerEmail
        c.queryItems = [
            URLQueryItem(name: "subject", value: String(format: subject, Spec.displayName)),
            URLQueryItem(name: "body", value: body),
        ]
        return c.url
    }

    // MARK: 응원 단계

    /// 지금 단계와 다음 단계까지 남은 만큼, 그리고 다음 단계에서 받는 것. 단계 전체 목록은 두지 않는다
    /// (다섯 단계를 다 늘어놓으면 낼 칸이 화면 밖으로 밀린다).
    private var levelCard: some View {
        let level = tipJar.level
        let next: LeeoSupporterLevel? = level == nil ? .supporter : level?.next
        return VStack(alignment: .leading, spacing: 14) {
            LeeoThanksHeart(color: levelColor(level))
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
            levelNow(level)
            if let next {
                progress(from: level?.need ?? 0, to: next)
            } else {
                Text(L("가장 높은 단계예요. 늘 고마워요.", comment: "Supporter: reached the top level"))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.surface))
    }

    /// 지금 단계 한 줄: 큰 그림 · 단계 이름 · 지금까지 쌓은 잔 수.
    private func levelNow(_ level: LeeoSupporterLevel?) -> some View {
        // 그림은 카드 맨 위의 고맙다는 하트(LeeoThanksHeart)가 맡는다 — 여기 또 두지 않는다
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(level?.title ?? L("응원 단계", comment: "Supporter: level card title before the first tip"))
                    .font(.title3.bold())
                    .foregroundStyle(theme.text)
                Text(tipJar.points > 0
                     ? String(format: L("지금까지 커피 %d잔만큼 응원했어요", comment: "Supporter: total support so far, counted in cups of coffee. %d = cups"), tipJar.points)
                     : L("커피 한 잔이면 응원자가 돼요", comment: "Supporter: before the first tip, one coffee makes you a supporter"))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// 다음 단계까지의 막대와 남은 만큼(잔 수 · 이 나라 돈).
    private func progress(from start: Int, to next: LeeoSupporterLevel) -> some View {
        let left = max(next.need - tipJar.points, 0)
        let line = tipJar.price(ofCups: left).map {
            String(format: L("%1$@까지 커피 %2$d잔(%3$@) 남았어요", comment: "Supporter: what is left to the next level. %1$@ = level, %2$d = cups of coffee, %3$@ = that amount in local currency"),
                   next.title, left, $0)
        } ?? String(format: L("%1$@까지 커피 %2$d잔 남았어요", comment: "Supporter: what is left to the next level. %1$@ = level, %2$d = cups of coffee"),
                    next.title, left)
        return VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: Double(tipJar.points - start), total: Double(max(next.need - start, 1)))
                .tint(theme.accent)
                .accessibilityHidden(true)
            Text(line)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Label(next.perks, systemImage: next.symbol)
                .font(.body)
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    /// 단계의 색. 동반자부터는 금빛.
    private func levelColor(_ level: LeeoSupporterLevel?) -> Color {
        level?.isGold == true ? LeeoSupporterBadge.gold : theme.accent
    }

    /// 연 보상. 단골: 후원자 아이콘 · 다음 기능에 한 표, 후견인: 베타.
    @ViewBuilder
    private var rewards: some View {
        if let level = tipJar.level, level >= .regular {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { rewardButtons(level) }
                VStack(alignment: .leading, spacing: 10) { rewardButtons(level) }
            }
        }
    }

    @ViewBuilder
    private func rewardButtons(_ level: LeeoSupporterLevel) -> some View {
        #if os(iOS)
        if let icon = tipJar.config.supporterIcon, UIApplication.shared.supportsAlternateIcons {
            let using = iconName == icon
            Button {
                let target = using ? nil : icon
                UIApplication.shared.setAlternateIconName(target) { error in
                    if error == nil { Task { @MainActor in iconName = target } }
                }
            } label: {
                pill(using ? L("원래 아이콘으로", comment: "Supporter reward: switch back to the default app icon")
                           : L("후원자 아이콘 쓰기", comment: "Supporter reward: use the supporter-only app icon"), filled: !using)
            }
            .buttonStyle(.plain)
        }
        #endif
        if let vote = mail(subject: L("[한 표] %@", comment: "Supporter reward: vote mail subject. %@ = app name"), body: voteBody) {
            Link(destination: vote) {
                pill(L("다음 기능에 한 표", comment: "Supporter reward: vote for the next feature"), filled: false)
            }
        }
        if level >= .patron,
           let beta = tipJar.config.betaURL
            ?? mail(subject: L("[베타 신청] %@", comment: "Supporter reward: beta request mail subject. %@ = app name"),
                    body: L("TestFlight 초대를 받을 이메일:\n", comment: "Supporter reward: beta request mail body")) {
            Link(destination: beta) {
                pill(L("베타 함께하기", comment: "Supporter reward: join the TestFlight beta"), filled: false)
            }
        }
    }

    /// 한 표 메일 본문. 만들고 있거나 다음에 만들 기능을 미리 보여 주고 하나 고르게 한다.
    private var voteBody: String {
        let items = (Spec.roadmap.building + Spec.roadmap.planned).map { "- \($0.title)" }
        return ([L("가장 기다리는 기능을 하나 골라 남겨 주세요.", comment: "Supporter reward: vote mail body")] + [""] + items)
            .joined(separator: "\n") + "\n"
    }

    /// 낼 칸. 누르면 고르기만 하고, 내는 것은 떠 있는 응원하기 단추다.
    @ViewBuilder
    private var tiers: some View {
        if let previewPrices {
            VStack(spacing: 10) {
                ForEach(Array(previewPrices.enumerated()), id: \.offset) { index, price in
                    tierRow(tier: LeeoTipTier(index: index, of: previewPrices.count), price: price, id: "\(index)")
                }
            }
        } else {
            storeTiers
        }
    }

    @ViewBuilder
    private var storeTiers: some View {
        #if canImport(StoreKit)
        if tipJar.products.isEmpty {
            ProgressView().padding(.vertical, 24)
        } else {
            VStack(spacing: 10) {
                ForEach(Array(tipJar.products.enumerated()), id: \.element.id) { index, product in
                    tierRow(tier: tipJar.tier(for: product.id, fallbackIndex: index), price: product.displayPrice, id: product.id)
                }
            }
        }
        #endif
    }

    /// 고른 칸. 아직 안 골랐으면 가장 작은 칸(첫 응원은 가볍게).
    private var currentID: String? {
        if let selectedID { return selectedID }
        if previewPrices != nil { return "0" }
        #if canImport(StoreKit)
        return tipJar.products.first?.id
        #else
        return nil
        #endif
    }

    private func tierRow(tier: LeeoTipTier, price: String, id: String) -> some View {
        LeeoOptionRow(title: tier.title, detail: tierLevelLine(tier), symbol: tier.symbol, price: price,
                      selected: currentID == id) {
            selectedID = id
        }
    }

    /// 떠 있는 단추. 미리보기면 보여 주기만 한다.
    private var tipButton: some View {
        LeeoPrimaryButton(title: L("응원하기", comment: "Tip ask card: open the tip jar"), isWorking: tipJar.isWorking) {
            guard previewPrices == nil else { return }
            #if canImport(StoreKit)
            guard let product = tipJar.products.first(where: { $0.id == currentID }) else { return }
            Task { await tipJar.purchase(product, using: { try await purchaseAction($0) }) }
            #endif
        }
        .disabled(currentID == nil)
    }

    /// 그 칸을 내면 되는 단계. 무엇을 사면 어느 단계가 되는지 칸에서 바로 읽힌다.
    private func tierLevelLine(_ tier: LeeoTipTier) -> String {
        String(format: L("%@ 단계", comment: "Tip jar: the supporter level this tip reaches. %@ = level such as Regular"), tier.level.title)
    }
}

// MARK: - 단계

/// 팁 한 칸의 이름과 그림. 상품 이름은 App Store Connect 에서 언어마다 따로 적어야 해서 쓰지 않고,
/// **계약에 적은 순서**로 이름을 붙인다(작은 것 · 중간 · 큰 것). 계약에 둘이면 작은 것과 큰 것만 쓴다.
///
/// ⚠️ 불러온 상품 수가 아니라 **계약의 자리**로 정한다(`LeeoTipJar.tier(for:)`). 상품은 한 번에 하나씩 출시될 수 있다.
///    small · medium 만 나와 있을 때 불러온 수(2)로 정하면 medium 이 "큰 것" 이름을 단다.
struct LeeoTipTier: Equatable {
    enum Size: Equatable { case small, medium, large }
    let size: Size

    init(size: Size) {
        self.size = size
    }

    init(index: Int, of count: Int) {
        switch (index, count) {
        case (0, _): size = .small
        case (let i, let n) where i == n - 1: size = .large
        default: size = .medium
        }
    }

    var title: String {
        switch size {
        case .small:  return L("커피 한 잔", comment: "Tip jar: smallest tip")
        case .medium: return L("간식 한 번", comment: "Tip jar: middle tip")
        case .large:  return L("든든한 한 끼", comment: "Tip jar: largest tip")
        }
    }

    /// 이 칸을 한 번 내면 되는 단계. 화면이 칸 옆에 적는다.
    var level: LeeoSupporterLevel {
        LeeoSupporterLevel.allCases.first { $0.tip == size } ?? .supporter
    }

    var symbol: String {
        switch size {
        case .small:  return "cup.and.saucer.fill"
        case .medium: return "birthday.cake.fill"
        case .large:  return "fork.knife"
        }
    }
}
