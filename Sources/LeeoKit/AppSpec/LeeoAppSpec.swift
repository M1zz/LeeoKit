//
//  LeeoAppSpec.swift
//  LeeoKit
//
//  모든 앱이 반드시 구현해야 하는 계약.
//
//  LeeoKit 은 컴포넌트 모음이 아니라 **성숙도 계약**이다. 이 프로토콜을 만족한다는 것은
//  그 앱이 다음을 이미 결정했다는 뜻이다 —
//    · 수익모델과 그에 딸린 의무(페이월·복원·약관)         → `monetization`
//    · 개인정보/지원 링크                                  → `legal`
//    · 사용자 피드백을 받는 경로                            → `feedback`
//    · 완성도 체크리스트에서 무엇을 했고 무엇이 해당 없는지  → `capabilities`
//
//  "나중에 정하지"를 컴파일 에러로 바꾸는 게 목적이다. 항목을 빼먹으면 빌드가 실패한다.
//
//  사용 예:
//      enum MyAppSpec: LeeoAppSpec {
//          static let appName = "MyApp"
//          static let developerEmail = "leeo@kakao.com"
//          static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.Ysoup.MyApp")
//          static let legal = LeeoLegalConfig(
//              privacyURL: URL(string: "https://ysoup.io/myapp/privacy")!,
//              supportURL: URL(string: "https://ysoup.io/myapp/support")!)
//          static let monetization = LeeoMonetization.free
//      }
//

import Foundation

public protocol LeeoAppSpec {
    /// 앱을 가리키는 **식별 이름**. 피드백·사용 기록(CloudKit 레코드의 `appName`), 메일 제목, 로그,
    /// 매니페스트가 이 값으로 앱을 묶는다 — 바꾸면 지난 기록과 갈라진다.
    /// 화면에 보이는 이름은 `displayName` 이다 (언어마다 다를 수 있다).
    static var appName: String { get }

    /// 화면에 보이는 앱 이름 — 만족도 질문, 페이월 제목, "설정 > (앱 이름) > 알림" 안내에 쓴다.
    /// 기본값은 기기 언어로 현지화된 홈 화면 이름(`CFBundleDisplayName` → `CFBundleName`,
    /// 현지화된 InfoPlist.strings 먼저)이고, 둘 다 없으면 `appName`.
    /// iOS 설정 앱에 보이는 이름과 같아야 하므로 보통은 덮어쓰지 않는다.
    static var displayName: String { get }

    /// 피드백 이메일 폴백 수신 주소
    static var developerEmail: String { get }

    /// 피드백 시스템 설정 (CloudKit 컨테이너 등)
    static var feedback: LeeoFeedbackConfig { get }

    /// 개인정보 처리방침·지원 페이지 링크. **기본값 없음** — 모든 앱의 의무다.
    static var legal: LeeoLegalConfig { get }

    /// 수익모델. **기본값 없음** — "이 앱에 페이월이 필요한가"를 앱마다 다시 고민하지 않기 위해
    /// 한 번은 반드시 선언한다. 결제가 없으면 `.free` 또는 `.paidUpfront` 를 고르면 된다.
    /// 선언하는 순간 페이월 필요 여부·복원 의무·약관 링크 의무가 전부 따라온다.
    static var monetization: LeeoMonetization { get }

    /// App Store 숫자 ID — "리뷰 남기기" 딥링크에 사용. 미지정(nil)이면 시스템 리뷰 요청만 쓴다.
    /// (시스템 평점 프롬프트 `requestReview` 는 ID 없이도 동작한다.)
    static var appStoreID: String? { get }

    /// 완성도 체크리스트 선언. 미지정이면 전 항목 `.unknown` — "아직 안 봤음"으로 정직하게 집계된다.
    static var capabilities: LeeoCapabilities { get }

    /// 분석 이벤트 싱크. 미지정이면 no-op (분석을 안 쓰는 앱도 그대로 동작).
    static var analytics: any LeeoAnalytics { get }

    /// `LeeoFamilyCatalog` 안에서 이 앱을 가리키는 열쇠. 소개 화면이 자기 자신을 빼는 데 쓴다.
    /// 미지정이면 `appStoreID` 로 카탈로그를 대조한다. 둘 다 없으면 자기 자신도 목록에 남는다.
    static var familyID: String? { get }

    /// 이 앱에서 **가장 먼저** 권할 앱들의 카탈로그 id, 권할 순서대로.
    /// 두 앱이 한 짝으로 만들어졌을 때(아이폰 앱 ↔ 맥 앱) 짝을 목록 맨 앞에, 따로 세운다.
    /// 미지정이면 비어 있고, 목록은 "지금 기기에서 받을 수 있는 앱이 앞" 순서 그대로다.
    static var familyFeatured: [String] { get }

    /// 사용 통계가 켜진 앱에서 LeeoKit 이 `app_open` 을 **하루 한 번** 알아서 보낼지.
    /// 미지정이면 켬(true). 허브의 DAU·잔존·버전별 안정성 카드가 이 이벤트로 "그날 왔다"를 센다.
    /// 끄는 경우는 드물다: 앱이 스스로 다른 기준(예: 백그라운드 실행 제외 규칙)으로 보내야 할 때뿐.
    static var sendsDailyAppOpen: Bool { get }

    /// 앞으로 만들 것(로드맵). 설정의 "앞으로 만들 기능" 화면(`LeeoRoadmapView`)이 보여 준다.
    /// 개발하다 "다음에" 가 생기면 여기에 한 줄을 더한다. 미지정이면 비어 있다.
    static var roadmap: [LeeoRoadmapItem] { get }

    /// 인앱 결제(페이월) 설정. **보통 선언하지 않는다** — `monetization` 에서 자동으로 유도된다.
    /// 직접 선언하면 그 값이 우선하지만, `monetization` 과 어긋나면 Preflight 가 잡아낸다.
    static var paywall: LeeoPaywallConfig? { get }

    /// 위젯·익스텐션과 나눠 쓰는 앱 그룹. 금고(`LeeoVault`)가 그 안의 기록도 함께 떠 둔다.
    /// 미지정이면 비어 있다 — 앱 그룹에 기록을 두는 앱은 반드시 적는다.
    static var appGroups: [String] { get }

    /// 금고가 하루 한 번 최신 백업을 사용자 iCloud(피드백 허브 컨테이너의 private DB)에 올릴지.
    /// 미지정이면 켬. 그 컨테이너가 entitlements 에 없는 앱은 false 로 둔다 — 없는 컨테이너를 열면 앱이 죽는다.
    static var vaultUsesICloud: Bool { get }

    /// 내 데이터는 어디에 — 이 기기에만 있는 것 · 내 iCloud 에 가는 것 (→ LeeoDataPromiseView).
    static var dataPromise: LeeoDataPromise { get }

    /// 오래 쓴 사람에게 한 번 묻는 짧은 설문 · 인터뷰 제안 (→ LeeoInterview). 끄거나 문구만 바꾼다.
    static var interview: LeeoInterviewConfig { get }

    /// 베타 테스터 모집 — TestFlight 공개 링크 (→ LeeoBeta). 없으면 모집 줄이 서지 않는다.
    static var beta: LeeoBetaConfig? { get }
}

public extension LeeoAppSpec {
    static var appGroups: [String] { [] }
    static var vaultUsesICloud: Bool { true }
    static var dataPromise: LeeoDataPromise { LeeoDataPromise() }
    static var interview: LeeoInterviewConfig { LeeoInterviewConfig() }
    /// 기본값 — 모집하지 않는다.
    static var beta: LeeoBetaConfig? { nil }
    /// 기본값 — 현지화된 번들 표시 이름, 없으면 `appName`.
    static var displayName: String { LeeoAppDisplayName.resolve(fallback: appName) }

    /// 기본값 — 앱이 지정하지 않으면 딥링크형 "리뷰 남기기"는 숨기고 시스템 요청만 사용.
    static var appStoreID: String? { nil }

    /// 기본값. 카탈로그를 `appStoreID` 로 대조한다.
    static var familyID: String? { nil }

    /// 기본값 — 따로 앞세우는 앱 없음.
    static var familyFeatured: [String] { [] }

    /// 기본값 - 로드맵 없음.
    static var roadmap: [LeeoRoadmapItem] { [] }

    /// 기본값 - 하루 한 번 `app_open` 을 LeeoKit 이 보낸다.
    static var sendsDailyAppOpen: Bool { true }

    /// 기본값 — 선언하지 않은 항목은 전부 `.unknown`.
    static var capabilities: LeeoCapabilities { .undeclared }

    /// 기본값 — 아무 데도 보내지 않는다.
    static var analytics: any LeeoAnalytics { LeeoNoopAnalytics() }

    /// 수익모델에서 유도한 페이월 구성. 앱이 직접 선언하면 그쪽이 이긴다.
    static var paywall: LeeoPaywallConfig? { monetization.paywallConfig(legal: legal) }

    /// 무료 한도·프로 전용 기능 정책 (수익모델에서 유도).
    static var gate: LeeoGatePolicy { monetization.gate }

    /// 소비성 결제 구성 (크레딧 모델에만 존재).
    static var consumable: LeeoConsumableConfig? { monetization.consumableConfig }
}

/// 번들에서 화면용 앱 이름을 찾는다. 현지화 값 → 기본 Info.plist 값, 각각 표시 이름 → 번들 이름 순.
enum LeeoAppDisplayName {
    static func resolve(in bundle: Bundle = .main, fallback: String) -> String {
        let keys = ["CFBundleDisplayName", "CFBundleName"]
        for dict in [bundle.localizedInfoDictionary, bundle.infoDictionary] {
            for key in keys {
                if let name = dict?[key] as? String,
                   !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return name
                }
            }
        }
        return fallback
    }
}

/// 피드백 시스템의 CloudKit 연결 설정.
public struct LeeoFeedbackConfig: Sendable {
    /// CloudKit 컨테이너 식별자 (Public DB에 Feedback 레코드 저장)
    public let containerIdentifier: String

    /// Dashboard의 Record Type 이름 — 바꾸면 기존 피드백이 조회에서 빠진다
    public let recordType: String

    /// 새 피드백 푸시 구독 ID — 바꾸면 기존 기기의 구독을 해제할 수 없다
    public let subscriptionID: String

    /// 여러 앱이 컨테이너 하나를 공유(피드백 허브)할 때 앱 구분값 (레코드의 appId 필드).
    /// nil이면 appId 필드를 아예 쓰지 않는다 — 기존 단일 앱 스키마와 100% 호환.
    /// ⚠️ nil → 값 전환 시 Production 스키마에 appId 필드 배포가 선행되어야 한다.
    public let appIdentifier: String?

    /// 피드백에 사진을 함께 받을지. **기본은 받는다** (v3.75 — 그 전에는 안 받았다).
    ///
    /// 사진 필드는 `screenshot1` · `screenshot2` · `screenshot3` (Asset). 공용 허브(FeedbackHub)에는 배포돼 있다.
    /// 필드가 없는 컨테이너라도 피드백은 잃지 않는다 — 사진을 붙인 저장이 거부되면 `submit` 이 사진을 빼고
    /// 한 번 더 보내고, 빠진 사실을 자동 첨부 정보에 적는다. 사진을 안 붙인 제출은 그 필드를 쓰지 않는다.
    /// 사진을 받지 않을 앱만 `false` 를 넘긴다.
    public let acceptsScreenshots: Bool

    /// 개발자 답장을 담는 레코드 타입. 피드백 한 건에 답장 하나, 이름은 `reply-<피드백 recordName>`.
    ///
    /// ⚠️ Dashboard 에서 이 타입을 만들고(필드: `feedbackID` · `message` · `appId`, 모두 String)
    ///    Security Roles 의 World 에 **Read** 를 주고 Production 으로 배포해야 사용자가 답장을 읽는다.
    ///    배포 전에는 답장 조회가 조용히 빈 결과를 낸다(앱이 깨지지 않는다).
    public let replyRecordType: String

    public init(
        containerIdentifier: String,
        recordType: String = "Feedback",
        subscriptionID: String = "feedback-new-v1",
        appIdentifier: String? = nil,
        acceptsScreenshots: Bool = true,
        replyRecordType: String = "FeedbackReply"
    ) {
        self.containerIdentifier = containerIdentifier
        self.recordType = recordType
        self.subscriptionID = subscriptionID
        self.appIdentifier = appIdentifier
        self.acceptsScreenshots = acceptsScreenshots
        self.replyRecordType = replyRecordType
    }
}
