//
//  LeeoRoadmap.swift
//  LeeoKit
//
//  **앞으로 만들 것**을 사용자에게 보여 준다. 만들고 있는 것 · 다음에 만들 것 · 최근에 나온 것.
//
//  원본은 앱의 Spec 한 곳이다(`LeeoAppSpec.roadmap`). 개발하다 "이건 다음에" 가 생기면 거기에 한 줄을 더하고,
//  내보내면 `.shipped("버전")` 으로 옮긴다. 화면 · 번역은 따로 손대지 않는다(문구는 앱 카탈로그로 번역된다).
//
//  Spec 에서:
//      static var roadmap: [LeeoRoadmapItem] {[
//          .init(id: "sync.stable", status: .planned,
//                title: NSLocalizedString("기기 간 동기화 정식판", comment: "Roadmap item"),
//                detail: NSLocalizedString("지금은 베타예요. 더 안정되게 다듬어 정식으로 열어요.", comment: "Roadmap item detail")),
//      ]}
//
//  **미리 써 보기**: 큰 변화는 한 번에 모두에게 내지 않는다. 만들고 있는 항목에 `preview: true` 를 붙이면
//  그 줄에 스위치가 생기고(기본 꺼짐), 앱은 `LeeoPreview.isOn("id")` 또는
//  `@AppStorage(LeeoPreview.key("id"))` 로 새 화면과 지금 화면 중 하나를 고른다.
//  모두에게 낼 때는 항목을 `.shipped` 로 옮기고 앱에서 그 갈래와 옛 화면을 지운다.
//  시험 · 스크린샷은 실행 인자 `-leeo.preview.<id> YES` 로 켠다.
//
//  설정에서:
//      NavigationLink(LeeoRoadmapText.entry) { LeeoRoadmapView<MyAppSpec>() }
//  "이런 기능이 있으면 좋겠어요" 단추는 기능 제안으로 시작하는 의견 창을 스스로 연다. 앱의 창을 띄우려면 `onSuggest` 를 준다.
//

import SwiftUI

// MARK: - 항목

public struct LeeoRoadmapItem: Identifiable, Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        /// 지금 만들고 있다(다음 업데이트에 들어갈 것 포함).
        case building
        /// 다음에 만들 것.
        case planned
        /// 나왔다. 몇 버전에서.
        case shipped(String)
    }

    /// 앱 안에서 고정된 이름("sync.stable"). 문구가 바뀌어도 같은 항목이다.
    public let id: String
    public let status: Status
    /// 화면에 보이는 이름. 앱이 `NSLocalizedString` 으로 넘긴다.
    public let title: String
    public let detail: String?
    /// 만들고 있는 동안 사용자가 스위치로 먼저 켜 볼 수 있다. `.building` 일 때만 스위치가 보인다.
    public let preview: Bool

    public init(id: String, status: Status, title: String, detail: String? = nil, preview: Bool = false) {
        self.id = id
        self.status = status
        self.title = title
        self.detail = detail
        self.preview = preview
    }

    /// 지금 스위치를 보여 줄 항목인가.
    var offersPreview: Bool { preview && status == .building }
}

public extension LeeoRoadmapItem {
    /// 화면을 새로 짰을 때 쓰는 항목 — 문구는 LeeoKit 이 모든 언어로 갖고 있다.
    /// 만들고 있는 동안에는 스위치로 먼저 켜 볼 수 있고, 모두에게 낼 때 `status` 만 `.shipped` 로 바꾼다.
    static func newDesign(id: String = "design.new", status: Status = .building) -> LeeoRoadmapItem {
        .init(id: id, status: status,
              title: L("새 디자인", comment: "Roadmap item: the app's screens were redesigned"),
              detail: L("화면을 새로 짰어요. 갑자기 바뀌면 낯설 수 있어서, 원하는 분만 먼저 켜 볼 수 있게 했어요.",
                        comment: "Roadmap item detail: redesign is opt-in first so the change is not sudden"),
              preview: true)
    }
}

// MARK: - 미리 써 보기

/// 만들고 있는 것을 먼저 켜 보는 스위치. 값은 기기에만 있고 기본은 꺼짐이다.
public enum LeeoPreview {
    /// `@AppStorage` 에 넘길 열쇠. 로드맵 항목의 `id` 를 그대로 쓴다.
    public static func key(_ id: String) -> String { "leeo.preview." + id }

    public static func isOn(_ id: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(id))
    }

    public static func set(_ id: String, on: Bool, defaults: UserDefaults = .standard) {
        defaults.set(on, forKey: key(id))
    }
}

public extension Array where Element == LeeoRoadmapItem {
    var building: [LeeoRoadmapItem] { filter { $0.status == .building } }
    var planned: [LeeoRoadmapItem] { filter { $0.status == .planned } }
    /// 나온 것. 최근 것 몇 개만 보여 준다(오래된 것은 릴리즈 노트의 몫).
    func shipped(limit: Int = 5) -> [LeeoRoadmapItem] {
        Array(filter { if case .shipped = $0.status { return true }; return false }.prefix(limit))
    }
}

// MARK: - 앱이 쓰는 문구

public enum LeeoRoadmapText {
    /// 설정 행 이름.
    public static var entry: String { L("앞으로 만들 기능", comment: "Roadmap: settings entry") }
}

// MARK: - 필름 (계획이 바뀌었을 때 한 번 트는 연출)

enum LeeoRoadmapFilm {
    static let seenKey = "leeo.roadmap.film.seen"

    /// 지금 계획의 지문 — 만들고 있는 것과 다음에 만들 것의 id. 이것이 바뀌면 필름을 다시 튼다.
    static func signature(_ items: [LeeoRoadmapItem]) -> String {
        (items.building + items.planned).map(\.id).joined(separator: "|")
    }

    static func shouldPlay(signature: String, seen: String?) -> Bool {
        !signature.isEmpty && signature != seen
    }

    /// 필름 칸에 적을 것 — 만들고 있는 것 먼저.
    static func frames(_ items: [LeeoRoadmapItem]) -> [LeeoStageFilmFrame] {
        items.building.map { LeeoStageFilmFrame(label: L("만들고 있어요", comment: "Roadmap section: in progress"), title: $0.title) }
            + items.planned.map { LeeoStageFilmFrame(label: L("다음에 만들어요", comment: "Roadmap section: planned"), title: $0.title) }
    }
}

// MARK: - 화면

public struct LeeoRoadmapView<Spec: LeeoAppSpec>: View {
    @Environment(\.leeoStyle) private var theme
    private let items: [LeeoRoadmapItem]
    private let onSuggest: (() -> Void)?
    private let emailFallback: ((String, String) -> Bool)?
    @State private var suggesting = false
    @State private var filming = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - onSuggest: "이런 기능이 있으면 좋겠어요" 를 누르면 부른다. nil 이면 LeeoKit 의 의견 창을 연다(워치에는 단추가 없다).
    ///   - emailFallback: 앱 자체 메일 창 (LeeoFeedbackView 와 같은 규약).
    public init(onSuggest: (() -> Void)? = nil, emailFallback: ((String, String) -> Bool)? = nil) {
        self.items = Spec.roadmap
        self.onSuggest = onSuggest
        self.emailFallback = emailFallback
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(L("지금 만들고 있는 것과 다음에 만들 것이에요. 순서와 시기는 바뀔 수 있어요.",
                       comment: "Roadmap: explanation at the top"))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                if items.isEmpty {
                    Text(L("아직 적어 둔 계획이 없어요.", comment: "Roadmap: empty"))
                        .font(.body)
                        .foregroundStyle(theme.textMuted)
                }
                section(L("만들고 있어요", comment: "Roadmap section: in progress"),
                        symbol: "hammer.fill", items.building)
                section(L("다음에 만들어요", comment: "Roadmap section: planned"),
                        symbol: "calendar", items.planned)
                section(L("최근에 나왔어요", comment: "Roadmap section: recently shipped"),
                        symbol: "checkmark.seal.fill", items.shipped())

                if let suggest {
                    Button(action: suggest) {
                        Label(L("이런 기능이 있으면 좋겠어요", comment: "Roadmap: suggest a feature button"),
                              systemImage: "lightbulb")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous)
                                .fill(theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(LeeoRoadmapText.entry)
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        // 계획이 새로 생기거나 바뀌었을 때 한 번 — 필름이 지나가고 목록이 선다.
        .overlay {
            if filming {
                LeeoStageScreen(kind: .roadmap(title: LeeoRoadmapText.entry, frames: LeeoRoadmapFilm.frames(items)),
                                closeAfter: 0) { filming = false }
            }
        }
        .leeoStageHidesBarIfPlaying(filming)
        .onAppear {
            let signature = LeeoRoadmapFilm.signature(items)
            let seen = UserDefaults.standard.string(forKey: LeeoRoadmapFilm.seenKey)
            guard LeeoStagePolicy.plays(.roadmap, reduceMotion: reduceMotion),
                  LeeoRoadmapFilm.shouldPlay(signature: signature, seen: seen) else { return }
            UserDefaults.standard.set(signature, forKey: LeeoRoadmapFilm.seenKey)
            filming = true
        }
        #endif
        #if !os(watchOS)
        .sheet(isPresented: $suggesting) {
            // 자기 NavigationStack 과 닫기 단추를 갖고 있다 — 감싸지 않는다.
            LeeoFeedbackView<Spec>(initialType: .feature, emailFallback: emailFallback)
        }
        #endif
    }

    var suggest: (() -> Void)? {
        #if os(watchOS)
        return onSuggest
        #else
        return onSuggest ?? { suggesting = true }
        #endif
    }

    @ViewBuilder
    private func section(_ title: String, symbol: String, _ list: [LeeoRoadmapItem]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label(title, systemImage: symbol)
                    .font(.headline)
                    .foregroundStyle(theme.text)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().padding(.leading, 16) }
                        row(item)
                        if item.offersPreview { PreviewSwitch(id: item.id) }
                    }
                }
                .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.surface))
            }
        }
    }

    private func row(_ item: LeeoRoadmapItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            let title = Text(item.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(theme.text)
            if case .shipped(let version) = item.status {
                let shipped = Text(String(format: L("%@에 나옴", comment: "Roadmap: shipped in version %@"), version))
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                // 한 줄에 안 들어가면 나온 버전을 이름 아래로
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) { title; Spacer(minLength: 8); shipped }
                    VStack(alignment: .leading, spacing: 4) { title; shipped }
                }
            } else {
                title
            }
            if let detail = item.detail {
                Text(detail)
                    .font(.body)
                    .foregroundStyle(theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 한 항목의 미리 써 보기 스위치.
private struct PreviewSwitch: View {
    @Environment(\.leeoStyle) private var theme
    @AppStorage private var isOn: Bool

    init(id: String) {
        _isOn = AppStorage(wrappedValue: false, LeeoPreview.key(id))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(L("미리 써 보기", comment: "Roadmap: switch that turns on a feature still being built"), isOn: $isOn)
                .font(.body)
                .foregroundStyle(theme.text)
                .tint(theme.accent)
            Text(L("켜면 지금 바로 써 볼 수 있어요. 써 보고 의견을 보내 주세요.",
                   comment: "Roadmap: explanation under the preview switch"))
                .font(.body)
                .foregroundStyle(theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }
}
