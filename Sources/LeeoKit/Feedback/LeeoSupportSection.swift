//
//  LeeoSupportSection.swift
//  LeeoKit
//
//  설정 화면에 넣는 표준 "지원" 행 묶음 — 피드백 보내기 + (마스터 모드) 개발자 인박스.
//  새 앱은 설정 List/Form 안에 이 한 줄이면 피드백 시스템이 켜진다:
//
//      Section(...) {
//          LeeoSupportSection<MyAppSpec>(showInbox: masterModeEnabled)
//      }
//
//  새로 짜는 설정 화면은 이것을 직접 쓰지 않고 `LeeoSupportSections`(지원 · 정보 두 칸)나
//  `LeeoSettingsList`(설정 뼈대)를 쓴다 — 모든 앱이 같은 칸, 같은 줄, 같은 순서다(Settings/LeeoSettingsSystem.swift).
//

// watchOS 에는 없다 — 리뷰 요청 · 메일 · 인박스가 손목에는 없다.
#if !os(watchOS)
import SwiftUI
#if canImport(StoreKit)
import StoreKit
#endif

public struct LeeoSupportSection<Spec: LeeoAppSpec>: View {
    /// 어느 줄을 세울지. 한 칸에 열 줄 가까이 서던 것을 둘로 나눈다.
    public enum Part: Sendable {
        /// 예전처럼 한 칸에 모두(앞으로 만들 기능 · 친구에게 소개하기는 앱이 따로 단다).
        case all
        /// 사용자가 말을 거는 줄: 피드백 · 리뷰 · 앞으로 만들 기능 · 친구에게 소개하기.
        case support
        /// 읽고 확인하는 줄: Siri와 단축어 · 함께 쓰는 앱 · 내 데이터는 어디에 · 약관 · 백업 · 버전.
        case about
    }

    private let part: Part
    private let showInbox: Bool
    private let emailFallback: ((String, String) -> Bool)?
    private let showLegalLinks: Bool
    private let showFamily: Bool
    private let showDataPromise: Bool

    /// - Parameters:
    ///   - showInbox: 개발자(마스터 모드) 인박스 행 노출 여부
    ///   - showLegalLinks: 계약(`Spec.legal`)에 선언된 개인정보·약관·삭제 링크 행 노출 여부.
    ///     기본 true — 링크가 앱 어딘가에 반드시 있어야 하는데 매번 손으로 넣다 빠뜨리기 때문이다.
    ///   - showFamily: "함께 쓰는 앱"(내가 만든 다른 앱 소개) 행 노출 여부. 기본 true - 모든 앱이 같은 자리에 갖는다.
    ///     설정의 다른 곳에 `LeeoFamilySettingsRow` 를 따로 둔 앱만 false 로 둔다(두 번 나오지 않게).
    ///   - showDataPromise: "내 데이터는 어디에"(개발자에게 보내는 데이터를 끄는 스위치가 있는 화면) 행 노출 여부.
    ///     기본 true - 보내는 것을 끌 길이 모든 앱에 있어야 한다. `LeeoDataPromiseLink` 를 따로 둔 앱만 false 로 둔다.
    ///   - emailFallback: 앱 자체 메일 컴포저 (LeeoFeedbackView와 동일 규약)
    public init(
        part: Part = .all,
        showInbox: Bool = false,
        showLegalLinks: Bool = true,
        showFamily: Bool = true,
        showDataPromise: Bool = true,
        emailFallback: ((String, String) -> Bool)? = nil
    ) {
        self.part = part
        self.showInbox = showInbox
        self.showLegalLinks = showLegalLinks
        self.showFamily = showFamily
        self.showDataPromise = showDataPromise
        self.emailFallback = emailFallback
    }

    @Environment(\.requestReview) private var requestReview
    @Environment(\.openURL) private var openURL
    /// 개발자 모드 — 앱 버전을 7번 탭하면 토글. 켜지면 접수된 피드백(인박스)이 보인다.
    @AppStorage("dev.masterMode") private var devMode = false

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    public var body: some View {
        if part != .about { supportRows }
        if part != .support { aboutRows }
    }

    @ViewBuilder
    private var supportRows: some View {
        NavigationLink(destination: LeeoFeedbackView<Spec>(emailFallback: emailFallback)) {
            Label(L("피드백 보내기", comment: "Feedback view title"),
                  systemImage: "envelope.badge")
        }
        LeeoSentFeedbackRow<Spec>()
        // 베타 테스터 — 계약에 TestFlight 링크가 있으면. 테스트 빌드면 테스터 안내, 아니면 조건이 맞는 사람에게만 모집.
        LeeoBetaRow<Spec>()
        // 리뷰 남기기 — appStoreID 가 있으면 작성 페이지로, 없으면 시스템 평점 프롬프트
        Button {
            if let id = Spec.appStoreID, let url = LeeoReviewRequest.writeReviewURL(appStoreID: id) {
                openURL(url)
            } else {
                LeeoReviewRequest.markRequested()
                requestReview()
            }
        } label: {
            LeeoRowLabel(L("리뷰 남기기", comment: "Write a review entry"), systemImage: "star.bubble")
        }
        .leeoSettingsRow()
        // 두 칸으로 나눈 설정에서는 이 두 줄도 여기서 단다 — 앱마다 자리가 달라지지 않게.
        if part == .support {
            if !Spec.roadmap.isEmpty {
                NavigationLink(destination: LeeoRoadmapView<Spec>(emailFallback: emailFallback)) {
                    Label(LeeoRoadmapText.entry, systemImage: "map")
                }
            }
            LeeoShareAppLink<Spec>()
        }
    }

    @ViewBuilder
    private var aboutRows: some View {
        // Siri와 단축어 — 앱이 App Shortcuts 를 내놓았으면 모든 앱에 같은 자리에 뜬다
        if !LeeoShortcuts.current.isEmpty {
            NavigationLink(destination: LeeoShortcutsView(appName: Spec.displayName)) {
                Label(LeeoShortcutsText.entry, systemImage: "square.2.layers.3d")
            }
        }
        // 공유 창 맨 앞에 두기 — 앱에 공유 확장이 묶여 있으면 저절로 뜬다
        #if os(iOS)
        LeeoShareFavoriteRow()
        #endif
        // 함께 쓰는 앱 - 같은 사람이 만든 다른 앱. 모든 앱에 같은 자리에 뜬다
        if showFamily {
            LeeoFamilySettingsRow<Spec>()
        }
        // 내 데이터는 어디에 - 개발자에게 보내는 데이터를 여기서 끈다. 모든 앱에 같은 자리에 뜬다
        if showDataPromise {
            LeeoDataPromiseLink<Spec>()
        }
        // 계약에 선언된 법적/지원 링크 — 앱이 따로 넣지 않아도 항상 존재한다.
        if showLegalLinks {
            ForEach(Spec.legal.displayLinks, id: \.url) { link in
                Link(destination: link.url) {
                    LeeoRowLabel(link.title, systemImage: "arrow.up.forward.square")
                }
            }
        }
        if showInbox || devMode {
            NavigationLink(destination: LeeoFeedbackInboxView<Spec>()) {
                Label(L("접수된 피드백 (개발자)", comment: "Feedback inbox settings entry (developer)"),
                      systemImage: "tray.full")
            }
        }
        #if canImport(SceneKit) && !os(visionOS)
        // 3D 연출 다섯 장면을 다시 틀어 본다 — 개발자 모드에서만.
        if devMode {
            NavigationLink(destination: LeeoStageGallery<Spec>()) {
                Label { Text(verbatim: "연출 미리 보기 (개발자)") } icon: { Image(systemName: "film") }
            }
        }
        #endif
        // 백업 및 복원 — 금고가 켜진 앱(bootstrap · LeeoVault.start)이면 모든 앱에 같은 자리에 뜬다
        if LeeoVault.isStarted {
            NavigationLink(destination: LeeoVaultView(appName: Spec.displayName)) {
                Label(LeeoVaultText.entry, systemImage: "externaldrive.badge.timemachine")
            }
        }
        // 새 버전 · 좋아진 점 - 팝업 대신 이 한 줄로만 알린다 (LeeoUpdate).
        LeeoUpdateRow()
        // 앱 버전 — 7번 탭하면 개발자 모드(인박스) 토글. 모든 앱에 공통 노출.
        HStack {
            Label(L("버전", comment: "App version row"), systemImage: "info.circle")
            Spacer()
            Text(appVersion).foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 7) { devMode.toggle() }
    }
}
#endif
