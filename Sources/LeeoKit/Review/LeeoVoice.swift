//
//  LeeoVoice.swift
//  LeeoKit
//
//  잘 쓰고 있는 사람에게 가끔, 한 문장만 묻는다.
//
//  만족도("즐겁게 쓰고 계신가요?")는 좋다 · 아쉽다 둘 중 하나만 알려 준다. 개발자가 알고 싶은 것은
//  그 너머다 — 어느 순간에 진짜 쓸모 있었는지, 무엇을 기대했는데 안 됐는지, 무엇이 더 있었으면
//  하는지. 긴 설문은 닫히니, 세 질문을 돌아가며 한 번에 하나, 한 문장만 받는다.
//
//  누구에게: 여러 날 여러 번 써 본 사람(`LeeoVoicePolicy`). 처음 써 보는 사람에게는 묻지 않는다.
//  언제: 마지막으로 물은 뒤 며칠이 지나고 그사이 새로 해낸 일(또는 실행)이 있을 때만.
//        리뷰 프롬프트를 띄운 직후에는 묻지 않는다. 연달아 넘기면 한 달 동안 조용히 있는다.
//  어디로: 피드백과 같은 허브(`LeeoFeedbackService`). `type` 이 `voice.*` 라 허브가 따로 묶는다.
//
//  앱이 할 일은 없다 — `.leeoSatisfactionCheck` 가 리뷰를 물을 때가 아니면 이것을 묻는다.
//  해낸 순간에 직접 묻고 싶으면 그 화면에 `.leeoVoiceCheck(Spec.self)` 를 단다.
//

#if !os(watchOS)
import SwiftUI

// MARK: - 질문

/// 한 문장 질문. 앞의 셋은 돌아가며 묻고(`rotation`), `notPaid` 는 유료를 안 산 사람에게 해낸 순간에만 아주 가끔.
/// rawValue 는 허브 레코드의 `type` 에 그대로 저장된다 — 바꾸지 않는다.
public enum LeeoVoiceQuestion: String, CaseIterable, Identifiable, Sendable {
    /// 쓸모 있었던 순간 — 무엇이 이 앱의 진짜 쓰임인지.
    case useful = "voice.useful"
    /// 기대했는데 안 된 것 — 무엇을 약속한 줄 알았는지.
    case unmet = "voice.unmet"
    /// 하나 더 있었으면 하는 것.
    case wish = "voice.wish"
    /// 유료를 아직 안 산 이유 — 무엇이 막는지(값 · 필요 · 몰라서).
    case notPaid = "voice.notPaid"

    /// 잘 쓰는 사람에게 돌아가며 묻는 차례.
    public static let rotation: [LeeoVoiceQuestion] = [.useful, .unmet, .wish]

    public var id: String { rawValue }

    /// 분석 이벤트 꼬리표(`voice_shown:useful`).
    var tag: String { String(rawValue.dropFirst("voice.".count)) }

    public var title: String {
        switch self {
        // 앱을 주어로 묻는다 — 빠지면 "당신이 못 해낸 일" 처럼 그 사람의 생활을 묻는 말로 읽힌다(중국어에서 실제로 그랬다).
        case .useful: return L("요즘 이 앱이 가장 쓸모 있었던 순간은 언제였나요?", comment: "Voice question: most useful moment — about THIS APP, name the app as the subject")
        // "있나요?" 로 물으면 "많아요" 한마디로 끝난다 — 무엇인지를 묻는다.
        case .unmet:  return L("이 앱에서 기대했는데 안 돼서 가장 아쉬웠던 건 무엇인가요?", comment: "Voice question: unmet expectation — asks WHAT it was (not a yes/no question). About THIS APP, never about the person's own life: name the app as the subject")
        case .wish:   return L("딱 하나 더 생긴다면 무엇이면 좋겠어요?", comment: "Voice question: one wished feature")
        case .notPaid: return L("이 앱의 유료 기능을 구매하지 않은 이유를 알려주세요.", comment: "Voice question: asked rarely to people who use the app but have not bought the paid version — why not")
        }
    }

    /// 빈 입력 칸의 안내. 아쉬운 점은 "많아요" 로 뭉뚱그리기 쉬워 하나만 짚어 달라고 한다.
    var placeholder: String {
        switch self {
        case .unmet: return L("가장 아쉬웠던 것 하나만 적어 주세요", comment: "Voice: answer placeholder for the unmet-expectation question — name just one thing")
        default: return L("한 문장이면 충분해요", comment: "Voice: answer placeholder")
        }
    }

    /// 먼저 누를 보기. 비어 있으면 글로만 받는다. 쓸모 질문은 제 고르개(조금 · 꽤 · 없으면 안 돼요)가 있다.
    /// `wish` 의 보기는 그 앱 로드맵에서 아직 안 나온 것이라, 답이 그대로 "먼저 만들 것" 투표가 된다.
    func choices(roadmap: [LeeoRoadmapItem]) -> [LeeoChoice] {
        switch self {
        case .useful: return []
        case .unmet:
            return [LeeoChoice(id: "missing", title: L("원하는 기능이 없었어요", comment: "Voice choice (unmet): a feature I wanted was missing")),
                    LeeoChoice(id: "hard", title: L("찾거나 쓰기 어려웠어요", comment: "Voice choice (unmet): hard to find or use")),
                    LeeoChoice(id: "slow", title: L("느리거나 오류가 있었어요", comment: "Voice choice (unmet): slow or had errors")),
                    LeeoChoice(id: "price", title: Self.priceTitle),
                    LeeoChoice(id: "none", title: L("아쉬운 점이 없었어요", comment: "Voice choice (unmet): nothing disappointed me"))]
        case .wish:
            return roadmap.filter { item in
                if case .shipped = item.status { return false }
                return true
            }
            .prefix(Self.maxWishes)
            .map { LeeoChoice(id: $0.id, title: $0.title) }
        case .notPaid:
            return [LeeoChoice(id: "price", title: Self.priceTitle),
                    LeeoChoice(id: "free", title: L("무료로도 충분해요", comment: "Voice choice (not paid): the free version is enough")),
                    LeeoChoice(id: "unaware", title: L("유료 기능이 있는 줄 몰랐어요", comment: "Voice choice (not paid): didn't know there was a paid version")),
                    LeeoChoice(id: "thinking", title: L("아직 고민 중이에요", comment: "Voice choice (not paid): still deciding"))]
        }
    }

    private static let maxWishes = 5
    private static var priceTitle: String {
        L("가격이 부담돼요", comment: "Voice choice: the price is too much for me")
    }

    /// 질문 아래 한 줄.
    var note: String {
        switch self {
        case .notPaid: return L("더 나은 앱이 되도록 노력하겠습니다.", comment: "Voice: note under the why-not-paid question — the developer promises to improve the app")
        default: return L("개발자가 한 줄씩 직접 읽어요.", comment: "Voice: the developer reads each line")
        }
    }
}

// MARK: - 정책

public struct LeeoVoicePolicy: Sendable {
    /// 잘 쓰는 사람 — 이만큼 켰고, 설치한 지 이만큼 지났고,
    public var minLaunches: Int
    public var minDaysSinceInstall: Int
    /// 해낸 일이 이만큼 있거나(`registerSignificantEvent`), 그것을 세지 않는 앱이면 이만큼 켰다.
    public var minSignificantEvents: Int
    public var minLaunchesWithoutEvents: Int
    /// 한 번 물은 뒤 다시 묻기까지 — 날짜와, 그사이 새로 해낸 일(없으면 새 실행).
    public var intervalDays: Int
    public var newEventsSinceLast: Int
    public var newLaunchesSinceLast: Int
    /// 리뷰 프롬프트를 띄운 뒤 이만큼은 묻지 않는다 — 한자리에서 두 번 묻지 않게.
    public var daysAfterReviewPrompt: Int
    /// 연달아 이만큼 넘기면 `quietDays` 동안 묻지 않는다.
    public var skipsBeforeQuiet: Int
    public var quietDays: Int
    /// 유료를 안 산 이유는 정말 가끔 — 이만큼 지나야 다시, 평생 이만큼까지.
    public var notPaidIntervalDays: Int
    public var notPaidMaxAsks: Int

    public init(minLaunches: Int = 5, minDaysSinceInstall: Int = 3,
                minSignificantEvents: Int = 3, minLaunchesWithoutEvents: Int = 10,
                intervalDays: Int = 5, newEventsSinceLast: Int = 2, newLaunchesSinceLast: Int = 3,
                daysAfterReviewPrompt: Int = 2, skipsBeforeQuiet: Int = 3, quietDays: Int = 30,
                notPaidIntervalDays: Int = 45, notPaidMaxAsks: Int = 3) {
        self.minLaunches = minLaunches
        self.minDaysSinceInstall = minDaysSinceInstall
        self.minSignificantEvents = minSignificantEvents
        self.minLaunchesWithoutEvents = minLaunchesWithoutEvents
        self.intervalDays = intervalDays
        self.newEventsSinceLast = newEventsSinceLast
        self.newLaunchesSinceLast = newLaunchesSinceLast
        self.daysAfterReviewPrompt = daysAfterReviewPrompt
        self.skipsBeforeQuiet = skipsBeforeQuiet
        self.quietDays = quietDays
        self.notPaidIntervalDays = notPaidIntervalDays
        self.notPaidMaxAsks = notPaidMaxAsks
    }

    public static let `default` = LeeoVoicePolicy()
}

// MARK: - 언제 무엇을 묻나

public enum LeeoVoice {
    /// 한 문장이라도 길게 쓰는 사람이 있다. 이보다 길면 자른다.
    public static let maxLength = 280

    /// 쓸모 정도 — 1 조금 · 2 꽤 · 3 없으면 안 돼요. "없으면 안 돼요" 의 몫이 그 앱을 꼭 필요로 하는
    /// 사람의 비율이다(허브 `Feedback.usefulness` 가 `쓸모: n/3` 줄을 읽는다).
    public static let usefulnessRange = 1...3

    /// 한 문장 옆에 붙여 보낼 그 사람의 사정. 같은 "느려요" 도 설치 1일차 무료 사용자와 30일차 유료
    /// 사용자는 뜻이 다르다. 허브는 `질문:` · `쓸모:` · `설치:` · `유료:` 줄을 읽는다 — 이름을 바꾸지 않는다.
    /// - Parameter isPaid: 유료 기능이 열렸나. 결제가 없는 앱이면 nil 이고 줄을 붙이지 않는다.
    /// 보기를 골랐으면 `고른 것:` 줄에 번역하지 않은 이름이 간다.
    static func contextLines(question: LeeoVoiceQuestion, usefulness: Int?, choice: LeeoChoice? = nil,
                             daysSinceInstall: Int, isPaid: Bool?) -> [String] {
        var lines = ["질문: \(question.tag)"]
        if question == .useful, let usefulness, usefulnessRange.contains(usefulness) {
            lines.append("쓸모: \(usefulness)/3")
        }
        if let choice { lines.append("고른 것: \(choice.id)") }
        lines.append("설치: \(max(0, daysSinceInstall))일")
        if let isPaid { lines.append("유료: \(isPaid ? "예" : "아니오")") }
        return lines
    }

    /// 지금 물을 질문. 물을 때가 아니면 nil.
    public static func nextQuestion(policy: LeeoVoicePolicy = .default,
                                    engagement: LeeoEngagement = .shared,
                                    now: Date = Date()) -> LeeoVoiceQuestion? {
        let events = engagement.significantEventCount
        let launches = engagement.launchCount
        guard launches >= policy.minLaunches,
              engagement.daysSinceInstall >= policy.minDaysSinceInstall,
              events >= policy.minSignificantEvents || launches >= policy.minLaunchesWithoutEvents
        else { return nil }

        if let quiet = engagement.voiceValue("quietUntil") as? Date, now < quiet { return nil }
        if let review = engagement.lastPromptDate(LeeoReviewRequest.promptID),
           days(from: review, to: now) < policy.daysAfterReviewPrompt { return nil }
        if let last = engagement.voiceValue("lastAsked") as? Date {
            guard days(from: last, to: now) >= policy.intervalDays else { return nil }
            let eventsThen = engagement.voiceValue("eventsAtAsk") as? Int ?? 0
            let launchesThen = engagement.voiceValue("launchesAtAsk") as? Int ?? 0
            let movedOn = events > 0
                ? events - eventsThen >= policy.newEventsSinceLast
                : launches - launchesThen >= policy.newLaunchesSinceLast
            guard movedOn else { return nil }
        }
        let index = engagement.voiceValue("nextIndex") as? Int ?? 0
        return LeeoVoiceQuestion.rotation[index % LeeoVoiceQuestion.rotation.count]
    }

    /// 유료를 안 산 이유를 물을 때인가 — 해낸 순간에 부른다. 잘 쓰는 사람(같은 문턱)이면서 유료가 아니고,
    /// 마지막으로 물은 지 `notPaidIntervalDays` 가 지났고, 평생 `notPaidMaxAsks` 번을 넘지 않았을 때만.
    /// - Parameter isPaid: 유료 기능이 열렸나. 결제가 없는 앱이면 nil — 묻지 않는다.
    public static func shouldAskNotPaid(isPaid: Bool?, policy: LeeoVoicePolicy = .default,
                                        engagement: LeeoEngagement = .shared, now: Date = Date()) -> Bool {
        guard isPaid == false,
              engagement.launchCount >= policy.minLaunches,
              engagement.daysSinceInstall >= policy.minDaysSinceInstall,
              engagement.significantEventCount >= policy.minSignificantEvents
        else { return false }
        if let quiet = engagement.voiceValue("quietUntil") as? Date, now < quiet { return false }
        if let review = engagement.lastPromptDate(LeeoReviewRequest.promptID),
           days(from: review, to: now) < policy.daysAfterReviewPrompt { return false }
        // 한 문장 질문을 방금 했으면 쉬게 한다.
        if let last = engagement.voiceValue("lastAsked") as? Date,
           days(from: last, to: now) < policy.daysAfterReviewPrompt { return false }
        guard (engagement.voiceValue("notPaidAsks") as? Int ?? 0) < policy.notPaidMaxAsks else { return false }
        if let last = engagement.voiceValue("notPaidLastAsked") as? Date,
           days(from: last, to: now) < policy.notPaidIntervalDays { return false }
        return true
    }

    /// 띄우는 순간 — 닫혀도 같은 질문을 바로 다시 묻지 않게 먼저 적는다.
    public static func markShown(_ question: LeeoVoiceQuestion, engagement: LeeoEngagement = .shared,
                                 now: Date = Date()) {
        if question == .notPaid {
            // 따로 센다 — 돌아가는 차례와 간격을 건드리지 않는다.
            engagement.setVoiceValue(now, "notPaidLastAsked")
            engagement.setVoiceValue((engagement.voiceValue("notPaidAsks") as? Int ?? 0) + 1, "notPaidAsks")
            LeeoAnalyticsCenter.track(.custom(name: "voice_shown:\(question.tag)", parameters: [:]))
            return
        }
        engagement.setVoiceValue(now, "lastAsked")
        engagement.setVoiceValue(engagement.significantEventCount, "eventsAtAsk")
        engagement.setVoiceValue(engagement.launchCount, "launchesAtAsk")
        let index = LeeoVoiceQuestion.rotation.firstIndex(of: question) ?? 0
        engagement.setVoiceValue(index + 1, "nextIndex")
        LeeoAnalyticsCenter.track(.custom(name: "voice_shown:\(question.tag)", parameters: [:]))
    }

    static func markSent(_ question: LeeoVoiceQuestion, engagement: LeeoEngagement = .shared) {
        engagement.setVoiceValue(0, "skips")
        LeeoAnalyticsCenter.track(.custom(name: "voice_sent:\(question.tag)", parameters: [:]))
    }

    static func markSkipped(policy: LeeoVoicePolicy = .default, engagement: LeeoEngagement = .shared,
                            now: Date = Date()) {
        let skips = (engagement.voiceValue("skips") as? Int ?? 0) + 1
        if skips >= policy.skipsBeforeQuiet {
            engagement.setVoiceValue(Calendar.current.date(byAdding: .day, value: policy.quietDays, to: now), "quietUntil")
            engagement.setVoiceValue(0, "skips")
        } else {
            engagement.setVoiceValue(skips, "skips")
        }
    }

    private static func days(from: Date, to: Date) -> Int {
        Calendar.current.dateComponents([.day], from: from, to: to).day ?? 0
    }
}

// MARK: - 화면

struct LeeoVoiceSheet<Spec: LeeoAppSpec>: View {
    let question: LeeoVoiceQuestion
    let policy: LeeoVoicePolicy
    let engagement: LeeoEngagement

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sent = false
    @State private var answered = false
    /// 쓸모 질문에서 고른 정도. 고르지 않아도 보낼 수 있다.
    @State private var usefulness: Int?
    /// 고른 보기. 고르기만 해도, 글만 써도 보낼 수 있다.
    @State private var choice: LeeoChoice?
    @FocusState private var focused: Bool

    private var choices: [LeeoChoice] { question.choices(roadmap: Spec.roadmap) }
    /// 누를 것이 있는 질문인가 — 있으면 글은 덧붙이는 칸이라 키보드를 먼저 올리지 않는다.
    private var hasPicker: Bool { question == .useful || !choices.isEmpty }
    private var message: String {
        LeeoChoice.message(choice?.title ?? usefulness.map(Self.usefulnessTitle), text: text)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if sent {
                    Label(L("고마워요! 잘 전해졌어요.", comment: "Voice: sent thanks"), systemImage: "heart.fill")
                        .font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(question.title)
                            .font(.title2.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(question.note)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    // 누르기만 하면 되는 것을 먼저, 글은 그다음
                    if question == .useful { usefulnessPicker }
                    if !choices.isEmpty { LeeoChoiceList(choices: choices, selection: $choice) }
                    answerField
                    VStack(spacing: 4) {
                        // 고른 칸과 같은 말: 쓸 수 있으면 글자색 · 바탕색을 뒤집어 가장 또렷하게
                        Button(action: send) {
                            Text(L("보내기", comment: "Voice: send"))
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .foregroundStyle(message.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(.background))
                                .background(Capsule().fill(message.isEmpty ? Color.primary.opacity(0.06) : Color.primary))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(message.isEmpty)
                        .animation(.snappy(duration: 0.2), value: message.isEmpty)
                        Button(L("다음에", comment: "Voice: not now")) { dismiss() }
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        #if os(iOS) || os(visionOS)
        // 높이를 못 박지 않는다 — 큰 글씨에서도 잘리지 않고, 키보드가 올라오면 끌어 올릴 수 있다.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        // 반만 올라온 창은 유리처럼 비쳐 뒤 화면과 섞인다 — 질문 창은 불투명하게
        #if os(iOS)
        .presentationBackground(Color(uiColor: .systemBackground))
        #else
        .presentationBackground { Rectangle().fill(.background) }
        #endif
        #else
        .frame(minWidth: 420, minHeight: 360)
        #endif
        .onAppear { focused = !hasPicker }
        // 보내지 않고 닫았으면 넘긴 것으로 센다 — "다음에" 든 쓸어내리기든.
        .onDisappear { if !answered { LeeoVoice.markSkipped(policy: policy, engagement: engagement) } }
    }

    /// 테두리 없는 둥근 칸. 앱 색과 상관없이 바탕보다 한 겹 짙게.
    private var answerField: some View {
        TextField(hasPicker ? L("조금 더 알려 주세요 (선택)", comment: "Survey: optional free-text field under the choices — tell us a little more")
                            : question.placeholder, text: $text, axis: .vertical)
            .lineLimit(hasPicker ? 1...6 : 3...6)
            .font(.body)
            .focused($focused)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.primary.opacity(0.06)))
            .onChange(of: text) { _, new in
                if new.count > LeeoVoice.maxLength { text = String(new.prefix(LeeoVoice.maxLength)) }
            }
            .onSubmit(send)
    }

    private func send() {
        let message = self.message
        guard !message.isEmpty, !answered else { return }
        answered = true
        LeeoVoice.markSent(question, engagement: engagement)
        let lines = LeeoVoice.contextLines(question: question, usefulness: usefulness, choice: choice,
                                           daysSinceInstall: engagement.daysSinceInstall, isPaid: Self.isPaid)
        // 보내기는 기다리지 않는다 — 못 가면(오프라인 · iCloud 없음) 그 한 줄은 놓친다. 다시 묻지 않는다.
        Task.detached {
            do {
                try await LeeoFeedbackService(spec: Spec.self).submit(
                    type: question.rawValue, message: message,
                    deviceInfo: LeeoFeedbackService.composeDeviceInfo(base: LeeoFeedbackService.baseDeviceInfo(),
                                                                      extra: lines))
            } catch {
                print("⚠️ [LeeoVoice.send] 한 문장을 보내지 못했습니다: \(error)")
            }
        }
        withAnimation { sent = true }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            dismiss()
        }
    }
}

extension LeeoVoiceSheet {
    /// 조금 · 꽤 · 없으면 안 돼요 — 누르면 고르고, 다시 누르면 푼다.
    var usefulnessPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("이 앱이 얼마나 쓸모 있나요?", comment: "Voice: how useful is this app"))
                .font(.headline)
            HStack(spacing: 8) {
                ForEach(Array(LeeoVoice.usefulnessRange), id: \.self) { level in
                    let isOn = usefulness == level
                    Button {
                        usefulness = isOn ? nil : level
                    } label: {
                        Text(Self.usefulnessTitle(level))
                            .font(.subheadline.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            // 고르면 글자색 · 바탕색을 뒤집는다 — 어느 앱 색에서도 대비가 가장 크다.
                            .foregroundStyle(isOn ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(isOn ? Color.primary : Color.primary.opacity(0.06))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .animation(.snappy(duration: 0.2), value: usefulness)
        }
    }

    static func usefulnessTitle(_ level: Int) -> String {
        switch level {
        case 1: return L("조금", comment: "Voice usefulness: a little")
        case 2: return L("꽤", comment: "Voice usefulness: quite")
        default: return L("없으면 안 돼요", comment: "Voice usefulness: can't do without it")
        }
    }

    /// 유료 기능이 열렸나. 결제 스토어가 없는 앱이면 nil.
    @MainActor static var isPaid: Bool? {
        #if canImport(StoreKit)
        let stores = LeeoStore.all
        return stores.isEmpty ? nil : stores.contains(where: \.hasPro)
        #else
        return nil
        #endif
    }
}

// MARK: - 자동으로 묻기

struct LeeoVoiceCheckModifier<Spec: LeeoAppSpec>: ViewModifier {
    let policy: LeeoVoicePolicy
    let engagement: LeeoEngagement
    let delay: Double
    @State private var question: LeeoVoiceQuestion?

    func body(content: Content) -> some View {
        content
            .task {
                guard LeeoVoice.nextQuestion(policy: policy, engagement: engagement) != nil else { return }
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard let next = LeeoVoice.nextQuestion(policy: policy, engagement: engagement),
                      LeeoPromptStage.shared.begin(next.rawValue, .ask) else { return }
                LeeoVoice.markShown(next, engagement: engagement)
                question = next
            }
            .onChange(of: question) { old, now in
                if now == nil, let old { LeeoPromptStage.shared.end(old.rawValue) }
            }
            .sheet(item: $question) { question in
                LeeoVoiceSheet<Spec>(question: question, policy: policy, engagement: engagement)
            }
    }
}

public extension View {
    /// 잘 쓰는 사람에게 때가 되면 한 문장을 묻는다(`LeeoVoicePolicy`). `.leeoSatisfactionCheck` 를 단 앱은
    /// 이미 들어 있다 — 해낸 순간의 화면(저장을 마친 화면 등)에서 따로 묻고 싶을 때 단다.
    func leeoVoiceCheck<Spec: LeeoAppSpec>(_ spec: Spec.Type,
                                           policy: LeeoVoicePolicy = .default,
                                           engagement: LeeoEngagement = .shared,
                                           delay: Double = LeeoPromptStage.askDelay) -> some View {
        modifier(LeeoVoiceCheckModifier<Spec>(policy: policy, engagement: engagement, delay: delay))
    }
}
#endif
