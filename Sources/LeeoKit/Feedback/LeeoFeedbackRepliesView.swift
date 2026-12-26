//
//  LeeoFeedbackRepliesView.swift
//  LeeoKit
//
//  이 기기에서 보낸 의견과 거기 달린 답장. 사용자 쪽 화면이다.
//  맨 위는 숫자 셋(보낸 의견 · 채택 · 답장, 누르면 그것만), 그 아래는 채택이 Plus · Pro 까지 몇 개 찼는지.
//
//  ⚠️ 열면 **서버에서 답장을 다시 읽고**, 다 그린 뒤 읽음으로 적는다. 먼저 읽음으로 적으면
//     방금 도착한 답장이 "새 답장" 표시 없이 섞여 들어온다.
//

// watchOS 에는 없다 — 답장 시트는 iPhone 에서.
#if !os(watchOS)
import SwiftUI

public struct LeeoFeedbackRepliesView<Spec: LeeoAppSpec>: View {
    @Environment(\.leeoStyle) private var theme

    @State private var items: [LeeoSentFeedback] = []
    /// 이 화면을 열 때 안 읽음이던 것. 읽음으로 적은 뒤에도 이번에는 "새 답장" 으로 보여 준다.
    @State private var freshIDs: Set<String> = []
    @State private var isLoading = false
    /// 선물 코드를 꺼내는 중인 의견.
    @State private var claiming: String?
    @State private var giftFailed: Set<String> = []
    /// 채택 지갑. 처음엔 이 기기에 남은 값, 열면 서버에서 다시 읽는다.
    @State private var wallet: LeeoFeedbackWallet?
    /// 바꿀지 묻는 중인 것.
    @State private var confirming: LeeoFeedbackShopItem?
    /// 바꾸는 중 · 코드를 꺼내는 중인 것("tier" 또는 쓴 기록 번호).
    @State private var spending: String?
    @State private var spendFailed = false
    @Environment(\.openURL) private var openURL
    /// 숫자를 눌러 고른 칸.
    @State private var shelf = LeeoSentFeedbackShelf.all
    /// 답장에 답하는 중인 의견.
    @State private var answering: LeeoSentFeedback?

    private var service: LeeoFeedbackService { LeeoFeedbackService(spec: Spec.self) }

    public init() {}

    public var body: some View {
        Group {
            if items.isEmpty && !isLoading {
                emptyState
            } else {
                List {
                    Section {
                        counts
                        if wallet != nil || !goals.isEmpty { walletCard }
                    }
                    .listRowBackground(theme.surface)
                    ForEach(items.filter(shelf.holds)) { item in
                        row(item)
                            .listRowBackground(theme.surface)
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(L("보낸 의견", comment: "Sent feedback list title"))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .task { await load() }
        .refreshable { await load() }
        // 개발자가 되물었을 때 그 자리에서 답하게 — 어느 의견에 대한 답인지 허브가 알도록 줄을 붙인다.
        .sheet(item: $answering) { item in
            LeeoFeedbackView<Spec>(initialType: .other, extraInfo: LeeoFeedbackLedger.answerLines(for: item))
        }
    }

    private func load() async {
        isLoading = true
        items = service.sentFeedback
        wallet = service.cachedWallet
        await service.refreshReplies()
        wallet = await service.refreshWallet()
        let latest = service.sentFeedback
        freshIDs.formUnion(latest.filter(\.hasUnreadReply).map(\.id))
        items = latest
        service.markRepliesSeen()
        isLoading = false
        // 읽은 것을 허브에 알린다 — 개발자가 답장이 닿았는지 안다.
        await service.sendReadReceipts()
    }

    // MARK: - 숫자 셋

    /// "보낸 의견 12 · 채택됨 3 · 개발자 답장 5" — 누르면 아래 목록이 그것만 보인다.
    private var counts: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(LeeoSentFeedbackShelf.allCases, id: \.self) { kind in
                let count = items.filter(kind.holds).count
                let isOn = shelf == kind
                Button {
                    shelf = isOn ? .all : kind
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: kind.symbol)
                            .foregroundColor(kind == .adopted ? .green : theme.accent)
                            .frame(height: 24)   // 그림마다 높이가 달라 숫자 줄이 어긋난다
                            .accessibilityHidden(true)
                        Text("\(count)")
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundColor(theme.text)
                        Text(kind.title)
                            .font(.body)
                            .foregroundColor(theme.textMuted)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: theme.radiusSm, style: .continuous)
                            .fill(theme.accent.opacity(isOn ? 0.14 : 0))
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(count == 0)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    /// 아직 지갑이 없을 때의 목표. 월 구독이 없는 앱이면 비어 있다.
    private var goals: [LeeoFeedbackShopItem] {
        LeeoFeedbackRewards.expectedItems(productIDs: Spec.paywall?.productIDs ?? [])
    }

    // MARK: - 한 건

    private func row(_ item: LeeoSentFeedback) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(typeName(item.type))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.accent)
                if item.adoption != nil {
                    Label(L("채택됨", comment: "Sent feedback: adopted badge"), systemImage: "checkmark.seal.fill")
                        .fontWeight(.semibold)
                        .foregroundColor(.green)
                }
                Spacer(minLength: 8)
                Text(item.sentAt, format: .dateTime.year().month().day())
                    .foregroundColor(theme.textMuted)
            }
            .font(.body)

            Text(item.excerpt)
                .font(.body)
                .foregroundColor(theme.text)
                .lineLimit(3)

            if let reply = item.reply {
                replyBubble(reply, isFresh: freshIDs.contains(item.id))
                Button {
                    answering = item
                } label: {
                    Label(L("답하기", comment: "Sent feedback: button under the developer's reply — write back to the developer"),
                          systemImage: "arrowshape.turn.up.left")
                        .font(.body.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.borderless)
                .tint(theme.accent)
                if let gift = item.gift {
                    giftCard(gift, for: item.id)
                }
            } else {
                Text(L("아직 답장이 없어요. 모든 의견은 개발자가 직접 읽어요.", comment: "Sent feedback: no reply yet"))
                    .font(.body)
                    .foregroundColor(theme.textMuted)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func replyBubble(_ reply: String, isFresh: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "arrowshape.turn.up.backward.fill")
                    .accessibilityHidden(true)
                Text(L("개발자 답장", comment: "Sent feedback: developer reply label"))
                    .fontWeight(.semibold)
                if isFresh {
                    Text(L("새 답장", comment: "Sent feedback: new reply badge"))
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(theme.accent))
                }
            }
            .font(.body)
            .foregroundColor(theme.accent)

            Text(reply)
                .font(.body)
                .foregroundColor(theme.text)
                .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radiusSm, style: .continuous)
                .fill(theme.accent.opacity(0.1))
        )
    }

    // MARK: - 채택 지갑

    /// "모은 채택 7개" 와 바꿀 수 있는 것들, 받은 코드. 아직 채택이 없으면 어떻게 모이는지 안내.
    @ViewBuilder
    private var walletCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let wallet {
                Label(String(format: L("모은 채택 %lld개", comment: "Sent feedback wallet: adoptions available to spend"),
                             wallet.balance),
                      systemImage: "checkmark.seal.fill")
                    .fontWeight(.semibold)
                    .foregroundColor(theme.text)
                Text(String(format: L("지금까지 채택 %1$lld개 · 쓴 것 %2$lld개", comment: "Sent feedback wallet: total earned and spent"),
                            wallet.earned, wallet.spent))
                    .foregroundColor(theme.textMuted)
                if wallet.items.isEmpty {
                    Text(L("이 앱엔 아직 바꿀 수 있는 것이 없어요.", comment: "Sent feedback wallet: nothing to exchange"))
                        .foregroundColor(theme.textMuted)
                }
                ForEach(wallet.items) { item in
                    shopRow(item, in: wallet)
                }
                if wallet.items.contains(where: { LeeoFeedbackRewards.isReward($0.tier) }) {
                    Text(LeeoFeedbackRewards.renewalNote)
                        .foregroundColor(theme.textMuted)
                }
                ForEach(wallet.spends.reversed()) { spend in
                    spendRow(spend)
                }
                if spendFailed {
                    Text(L("지금은 선물을 꺼내지 못했어요. 잠시 뒤에 다시 눌러 주세요.", comment: "Sent feedback: gift claim failed"))
                        .foregroundColor(theme.textMuted)
                }
            } else {
                Label(L("의견이 채택되면 쌓여요", comment: "Sent feedback: adoption program title"), systemImage: "gift")
                    .fontWeight(.semibold)
                    .foregroundColor(theme.text)
                let empty = LeeoFeedbackWallet(earned: 0, items: goals, appStoreID: nil, spends: [])
                ForEach(goals) { shopRow($0, in: empty) }
                Text(LeeoFeedbackRewards.renewalNote)
                    .foregroundColor(theme.textMuted)
            }
        }
        .font(.body)
        .padding(.vertical, 6)
        .confirmationDialog(
            confirming.map { String(format: L("채택 %1$lld개로 %2$@ 를 받을까요?", comment: "Sent feedback wallet: confirm exchange (cost, tier)"),
                                    $0.cost, LeeoFeedbackRewards.displayName($0.tier)) } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible
        ) {
            if let item = confirming {
                Button(L("바꾸기", comment: "Sent feedback wallet: exchange button")) {
                    Task { await buy(item) }
                }
            }
            Button(L("취소", comment: "Cancel"), role: .cancel) {}
        }
    }

    /// "Plus · 채택 5개  [바꾸기]" — 모자라면 "3개 더 모으면 돼요".
    private func shopRow(_ item: LeeoFeedbackShopItem, in wallet: LeeoFeedbackWallet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(LeeoFeedbackRewards.displayName(item.tier))
                    .fontWeight(.semibold)
                    .foregroundColor(theme.text)
                Text(String(format: L("채택 %lld개", comment: "Sent feedback wallet: price in adoptions"), item.cost))
                    .foregroundColor(theme.textMuted)
                Spacer(minLength: 8)
                if wallet.canBuy(item) {
                    Button {
                        confirming = item
                    } label: {
                        HStack(spacing: 6) {
                            if spending == item.tier { ProgressView() }
                            Text(L("바꾸기", comment: "Sent feedback wallet: exchange button"))
                                .fontWeight(.semibold)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(theme.accent)
                    .disabled(spending != nil)
                } else {
                    Text(String(format: L("%lld개 더 모으면 돼요", comment: "Sent feedback wallet: adoptions still needed"),
                                wallet.missing(for: item)))
                        .foregroundColor(theme.textMuted)
                }
            }
            if !wallet.canBuy(item) {
                LeeoAdoptionTrack(filled: wallet.balance, total: item.cost)
            }
        }
        .padding(.vertical, 2)
    }

    /// 받은 것 한 줄 — "Plus 를 받았어요  [App Store 에서 사용하기]".
    private func spendRow(_ spend: LeeoFeedbackSpend) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(String(format: L("%@ 를 받았어요", comment: "Sent feedback wallet: received tier"), LeeoFeedbackRewards.displayName(spend.tier)),
                  systemImage: "gift.fill")
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
            Button {
                Task { await redeem(spend) }
            } label: {
                HStack {
                    if spending == "\(spend.index)" { ProgressView() }
                    Text(spend.code == nil
                         ? L("코드 받기", comment: "Sent feedback wallet: fetch code button")
                         : L("App Store 에서 사용하기", comment: "Sent feedback: open redeem link button"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(theme.accent)
            .disabled(spending != nil)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radiusSm, style: .continuous)
                .stroke(theme.accent.opacity(0.4), lineWidth: 1)
        )
    }

    /// 채택을 써서 바꾸고, 받은 코드로 App Store 의 코드 사용 창을 연다(심사 3.1.1 — 여는 것은 App Store).
    private func buy(_ item: LeeoFeedbackShopItem) async {
        spending = item.tier
        spendFailed = false
        defer { spending = nil }
        do {
            let spend = try await service.buy(item)
            wallet = service.cachedWallet
            if let url = spend.redeemURL { openURL(url) }
        } catch {
            spendFailed = true
            wallet = await service.refreshWallet()
            print("❌ [LeeoFeedbackRepliesView.buy] \(error)")
        }
    }

    private func redeem(_ spend: LeeoFeedbackSpend) async {
        spending = "\(spend.index)"
        spendFailed = false
        defer { spending = nil }
        do {
            let ready = try await service.code(for: spend)
            wallet = service.cachedWallet
            if let url = ready.redeemURL { openURL(url) }
        } catch {
            spendFailed = true
            print("❌ [LeeoFeedbackRepliesView.redeem] \(error)")
        }
    }

    // MARK: - 채택 선물

    private func giftCard(_ gift: LeeoFeedbackGift, for id: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(String(format: L("의견이 채택됐어요. %@ 를 선물로 드려요.", comment: "Sent feedback: adopted, gift tier (Plus/Pro)"), LeeoFeedbackRewards.displayName(gift.tier)),
                  systemImage: "gift.fill")
                .font(.body.weight(.semibold))
                .foregroundColor(theme.text)
            Button {
                Task { await redeem(id) }
            } label: {
                HStack {
                    if claiming == id { ProgressView() }
                    Text(gift.code == nil
                         ? L("선물 받기", comment: "Sent feedback: claim gift button")
                         : L("App Store 에서 사용하기", comment: "Sent feedback: open redeem link button"))
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.accent)
            .disabled(claiming != nil)
            if giftFailed.contains(id) {
                Text(L("지금은 선물을 꺼내지 못했어요. 잠시 뒤에 다시 눌러 주세요.", comment: "Sent feedback: gift claim failed"))
                    .font(.body)
                    .foregroundColor(theme.textMuted)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: theme.radiusSm, style: .continuous)
                .stroke(theme.accent.opacity(0.4), lineWidth: 1)
        )
    }

    /// 코드를 꺼내(처음 한 번) App Store 의 코드 사용 창을 연다. 여는 것은 App Store 다(심사 3.1.1).
    private func redeem(_ id: String) async {
        claiming = id
        giftFailed.remove(id)
        defer { claiming = nil }
        do {
            let gift = try await service.claimGift(forFeedback: id)
            items = service.sentFeedback
            if let url = gift.redeemURL { openURL(url) }
        } catch {
            giftFailed.insert(id)
            print("❌ [LeeoFeedbackRepliesView.redeem] \(error)")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundColor(theme.textMuted)
                .accessibilityHidden(true)
            Text(L("이 기기에서 보낸 의견이 없어요", comment: "Sent feedback: empty title"))
                .font(.body)
                .fontWeight(.semibold)
                .foregroundColor(theme.text)
            Text(L("의견을 보내면 여기에 남고, 답장도 여기로 와요.", comment: "Sent feedback: empty hint"))
                .font(.body)
                .foregroundColor(theme.textMuted)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 한 문장 질문에 한 답은 유형 이름이 없다 — 그때 받은 질문을 그대로 보인다.
    private func typeName(_ raw: String) -> String {
        LeeoFeedbackType(rawValue: raw)?.localizedName ?? LeeoVoiceQuestion(rawValue: raw)?.title
            ?? LeeoInterview.typeName(raw) ?? raw
    }
}

// MARK: - 채택 칸

/// 채택 하나가 도장 하나. 찬 것과 남은 것을 세지 않고도 보게 한다. 끝에는 받을 선물.
/// 한 줄에 다 못 놓을 만큼 많으면(허브가 값을 올리면) 막대로 바뀐다.
private struct LeeoAdoptionTrack: View {
    let filled: Int
    let total: Int

    @Environment(\.leeoStyle) private var theme

    var body: some View {
        Group {
            if total <= 12 {
                HStack(spacing: 4) {
                    ForEach(0..<total, id: \.self) { index in
                        Image(systemName: index < filled ? "checkmark.seal.fill" : "seal")
                            .resizable()
                            .scaledToFit()
                            .foregroundColor(index < filled ? .green : theme.textMuted.opacity(0.5))
                            .frame(maxWidth: 26)
                    }
                    Image(systemName: "gift.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(theme.accent)
                        .frame(maxWidth: 26)
                }
            } else {
                ProgressView(value: Double(min(filled, total)), total: Double(total))
                    .tint(.green)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("채택됨", comment: "Sent feedback: adopted badge"))
        .accessibilityValue("\(min(filled, total))/\(total)")
    }
}

// MARK: - 설정 행

/// 설정에 두는 "보낸 의견" 행. 안 읽은 답장이 있으면 숫자 배지가 붙는다.
///
/// ⚠️ 보낸 적이 없으면 **행 자체가 없다.** 빈 목록으로 들어가는 문은 설정을 길게 만들 뿐이다.
/// ⚠️ 나타날 때 답장을 한 번 읽는다(`refreshReplies`). 실패해도 장부 값으로 그린다.
public struct LeeoSentFeedbackRow<Spec: LeeoAppSpec>: View {
    private let hasSent: Bool
    @State private var unread: Int

    private var service: LeeoFeedbackService { LeeoFeedbackService(spec: Spec.self) }

    /// ⚠️ 보냈는지는 **처음 그릴 때** 장부에서 바로 읽는다. 빈 `Group` 에 붙인 `.task` 는
    ///    돌지 않아서, 나타난 뒤에 정하려 하면 행이 영영 안 생긴다.
    public init() {
        let service = LeeoFeedbackService(spec: Spec.self)
        self.hasSent = !service.sentFeedback.isEmpty
        self._unread = State(initialValue: service.unreadReplyCount)
    }

    public var body: some View {
        if hasSent {
            NavigationLink(destination: LeeoFeedbackRepliesView<Spec>()) {
                HStack {
                    Label(L("보낸 의견", comment: "Sent feedback list title"),
                          systemImage: "tray.and.arrow.up")
                    Spacer()
                    if unread > 0 {
                        Text("\(unread)")
                            .font(.body.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.red))
                            .accessibilityLabel(String(format: L("새 답장 %d개", comment: "Sent feedback row: unread replies a11y"), unread))
                    }
                }
            }
            // 답장 화면에서 돌아오면 읽음이 반영돼 있어야 한다.
            .onAppear { unread = service.unreadReplyCount }
            .task { unread = await service.refreshReplies() }
        }
    }
}
#endif
