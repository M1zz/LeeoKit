# LeeoKit

여러 iOS/macOS 앱에서 반복되던 코드를 한 곳에서 관리하는 공유 Swift 패키지.

> 운영 규칙은 [docs/OPERATING_POLICY.md](docs/OPERATING_POLICY.md)를 따른다.
> 요약: **로드맵 없는 인프라.** 작업 중인 앱이 필요로 할 때만 그 자리에서 고치고,
> 안 쓰는 앱은 옛 버전에 핀 고정해 둔다.

**목표는 이 문장이 참이 되는 것이다 — "LeeoKit을 쓰는 앱은 성숙한 서비스다."**
그래서 LeeoKit은 컴포넌트 모음이 아니라 **계약**이다. 앱마다 매번 다시 고민하던 판단
(페이월이 필요한가, 약관 링크는 어디에, 크래시는 누가 보나)을 타입으로 묶어두고,
빠뜨리면 빌드가 실패하거나 프리플라이트가 잡는다.

## 설치

로컬 (개발/검증):
```swift
.package(path: "../LeeoKit")
```

원격 (안정화 후):
```swift
.package(url: "git@github.com:<me>/LeeoKit.git", from: "1.0.0")
```

## 수록 모듈

```swift
import LeeoKit

// 색상 hex 변환
let c = Color(hex: "#4FACFE")
let hex = c?.toHex()                 // "4FACFE"
let named = Color.fromName("blue")

// 이미지 유틸 (UIKit 환경)
let b64 = uiImage.toBase64()
let thumb = uiImage.constrainedSize(maxDimension: 1024)

// 햅틱 (macOS native에선 no-op)
HapticManager.shared.success()
```

## 원격 킬스위치 (LeeoRemoteFlags)

심사 없이 문제 기능을 끄는 최소 장치. 피드백·통계와 **같은 CloudKit 컨테이너**를 쓰므로
새 인프라가 필요 없다.

```swift
enum MyFlag: String, LeeoRemoteFlag, CaseIterable {
    case syncEnabled, paywallEnabled
}

// 앱 시작 시 1회 (App Group 을 주면 키보드·위젯도 같은 값을 읽는다)
LeeoRemoteFlags(spec: MyAppSpec.self, appGroupSuiteName: "group.com.x.y")
    .refreshInBackground(MyFlag.self)

// 쓰는 곳 — 네트워크를 타지 않고 즉시 반환
guard LeeoRemoteFlags.isEnabled(MyFlag.syncEnabled) else { return }
```

- ⚠️ **조회 실패 = 켬.** 네트워크가 없다고 기능이 꺼지면 킬스위치가 장애 원인이 된다.
- ⚠️ 갱신은 기본 6시간 쓰로틀 + 백그라운드. **즉시 전파되지 않는다.**
- Dashboard: 레코드 타입 `RemoteFlags` / recordName `flags_<appIdentifier>` /
  각 플래그 rawValue 를 **Int64**(1=켬, 0=끔). 필드를 안 만들면 켬으로 동작한다.

## 크래시·행 진단 (LeeoDiagnostics)

MetricKit 진단을 같은 허브에 쌓는다. 외부 SDK 0개 원칙을 유지하면서
**키보드·위젯 익스텐션의 메모리 종료(jetsam)까지** 잡을 수 있는 게 핵심이다.

```swift
// 앱 시작 시 1회 — 구독만 하고 즉시 반환(런치 비용 없음)
LeeoDiagnostics.shared.start(spec: MyAppSpec.self,
                             isEnabled: { LeeoRemoteFlags.isEnabled(MyFlag.diagnostics) })

// 뷰어(맥 앱 등)에서 조회
let reports = try await LeeoDiagnosticsReader.fetch(spec: MyAppSpec.self)
```

- ⚠️ 페이로드는 iOS 가 **하루 한 번꼴로 묶어서** 준다 → 실시간 알림용이 아니다.
- ⚠️ 시뮬레이터에선 거의 안 온다. macOS/Catalyst 는 자동으로 no-op.
- 보내는 것: 콜스택·앱 버전·OS·기기 종류. **설치 식별자도 안 붙인다.**
  App Privacy 는 `CrashData`(미연결·비추적)로 신고할 것.
- Dashboard: 레코드 타입 `CrashReport` (appId·kind·detail·appVersion·osVersion·deviceType·stack)

## 크래시 루프 가드 (LeeoCrashLoopGuard)

켤 때마다 같은 자리에서 죽는 일을 알아채고 다음 실행을 **세이프 모드**로 연다.
**앱 익스텐션(키보드·공유·위젯)에서 쓸 수 있게** 만든 것이다(Foundation 만 쓴다).
계기: ClipKeyboard 키보드 익스텐션이 뜰 때마다 죽었고, 본 앱의 런치 가드는 익스텐션을
지켜 주지 못해 사용자는 재설치 전까지 키보드를 못 썼다.

**익스텐션은 `LeeoCore` 제품만 연결한다** (v3.85). 가드와 `Color(hex:)` 는 `LeeoCore` 에 있고, `LeeoCore` 는
시스템 프레임워크만 쓰며 리소스 번들이 없다. 다른 LeeoKit 코드에 기대는 것은 넣지 않는다. 익스텐션에 `LeeoKit` 을 연결하면 페이월·선물·StoreKit·CloudKit
과 1.9MB 번들까지 함께 들어간다. 익스텐션 파일에서는 `import LeeoCore`, 본 앱은 `import LeeoKit`
그대로 둔다(LeeoKit 이 LeeoCore 를 다시 내보낸다).

```swift
// 키보드 익스텐션. App Group 에 두면 본 앱이 기록을 읽어 허브로 보낼 수 있다.
let crashGuard = LeeoCrashLoopGuard(name: "keyboard", defaults: appGroupDefaults)

override func viewDidLoad() {
    super.viewDidLoad()
    if crashGuard.beginLaunch() { showMinimalKeyboard(); return }   // true = 세이프 모드
    showFullKeyboard()
}
override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    crashGuard.markLaunchSucceededAfterSurvivalDelay()   // 기본 3초 살아 있으면 성공
}
override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    crashGuard.markLaunchSucceeded()   // 스스로 닫은 것은 죽은 것이 아니다
}

// 본 앱 (사용자가 앱을 열 때): 익스텐션이 몇 번 못 떴는지 허브로
let keyboardGuard = LeeoCrashLoopGuard(name: "keyboard", defaults: appGroupDefaults)
Task { await keyboardGuard.reportIncompleteLaunches(to: LeeoUsageReporter(spec: MySpec.self)) }
```

- 연속 `threshold`(기본 2)회 끝나지 못하면 세이프 모드. 한 번은 메모리 초과 같은 사고일 수 있다.
- 세이프 모드에서 무사히 뜨면 횟수가 0 으로 돌아가고, **그다음 실행은 평소대로** 연다.
  이번 프로세스의 `isInSafeMode` 는 끝까지 true (화면을 도중에 바꾸지 않는다).
- 같은 프로세스 안에서 `beginLaunch()` 를 다시 불러도(키보드는 뷰 컨트롤러를 여러 번 만든다) 세지 않는다.
- 허브 이벤트: `launch_incomplete:<name>` (한 번 보고에 최대 3건). 익스텐션에서 CloudKit 은
  전체 접근·iCloud 권한이 따로 필요하므로 **보통 본 앱이 보낸다.** 자기 통계 경로로 보내려면
  `takeUnreportedIncompleteLaunches()` 로 숫자만 가져간다.
- **죽은 것만 센다(v3.26.1).** 본 앱에서는 앱을 내리면 스스로 성공 표시를 하고, iOS 가 미리 띄운
  실행(prewarm)은 실제로 켜질 때(`didFinishLaunching`)까지 표식을 미룬다. `App.init` 에서 불러도 된다.
- 판정은 `LeeoCrashLoopPolicy` (순수 함수)에 있어 저장소 없이 시험한다.
- `reset()`: 설정의 "기록 초기화"나 테스트용.

LeeoKit 전체가 `APPLICATION_EXTENSION_API_ONLY=YES` 로 컴파일된다(v3.12 부터).
`UIApplication.shared` 를 쓰는 `LeeoReviewRequest.openWriteReview` 와 폐기 예정인
`enableNewFeedbackNotifications` 만 익스텐션에서 부를 수 없게 표시돼 있다.

## 앱 계약 (LeeoAppSpec)

앱이 공통으로 가져야 하는 항목을 컴파일 타임에 강제하는 프로토콜.
LeeoKit의 기능 컴포넌트는 이 준수 없이는 생성할 수 없다 — 항목을 빼먹으면 빌드가 실패한다.

```swift
enum MyAppSpec: LeeoAppSpec {
    static let appName = "MyApp"
    static let developerEmail = "leeo@kakao.com"
    static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.Ysoup.MyApp")

    // 모든 앱의 의무 — 기본값 없음
    static let legal = LeeoLegalConfig(
        privacyURL: URL(string: "https://ysoup.io/myapp/privacy")!,
        supportURL: URL(string: "https://ysoup.io/myapp/support")!)

    // "이 앱에 페이월이 필요한가"의 답 — 기본값 없음
    static let monetization = LeeoMonetization.free
}
```

필수 5항목(`appName`·`developerEmail`·`feedback`·`legal`·`monetization`)을 채우는 순간
페이월 필요 여부, 복원 의무, 약관 링크 의무, 설정 화면의 정책 링크 행이 전부 따라온다.
선택 항목은 `appStoreID`·`capabilities`·`analytics`·`paywall`·`displayName`.

- `appName` 은 **식별 이름**이다 — 피드백·사용 기록(CloudKit `appName`), 메일 제목, 로그, 매니페스트가 이 값으로 묶인다.
  바꾸면 지난 기록과 갈라지니 언어마다 바꾸지 않는다.
- 화면에 보이는 이름은 `displayName`(v3.16.2) — 만족도 질문, 페이월 제목, "설정 > (앱 이름) > 알림" 안내가 쓴다.
  기본값은 현지화된 `CFBundleDisplayName` → `CFBundleName` → `appName`. 그래서 앱의 InfoPlist(.xcstrings)에
  `CFBundleDisplayName` 을 언어별로 넣어 두면 따로 할 일이 없다. 없으면 모든 언어에 같은 이름이 보인다.

## 부트스트랩 — 계약을 실제로 켜는 한 줄

계약이 잘 채워져 있어도 앱이 호출을 안 하면 아무 일도 일어나지 않는다.
그 호출들을 한 줄로 묶는다.

```swift
@main struct MyApp: App {
    init() { LeeoKit.bootstrap(MyAppSpec.self) }
    // 원격 킬스위치까지: LeeoKit.bootstrap(MyAppSpec.self, flags: MyFlag.self)
}
```

켜지는 것 — 사용량 기록(리뷰 프롬프트의 근거) · 분석 싱크 등록 · 크래시/행 진단 구독 ·
사용현황 스냅샷 · 원격 플래그 갱신 · DEBUG 프리플라이트 감사.
전부 실패해도 앱은 정상 동작한다(가용성 우선).

## 사용 통계: 핵심 행동 (v3.72)

앱을 깐 이유가 되는 행동을 사용자가 실제로 한 순간에 한 줄:

```swift
LeeoAnalyticsCenter.track(.coreAction("capture"))   // 장표스냅: 찍었다
```

허브 잠재력 탭의 '새로 온 사람이 남나' 는 이것으로 **첫날 핵심 기능까지 간 사람**을 센다.
앱을 연 것 · 결제 화면 · 온보딩을 본 것은 핵심 행동이 아니다. 앱마다 하나나 둘만 단다.
`core_action:<행동>` 으로 나가고, 같은 행동은 **하루 한 번**만 나가니(아래 app_open 과 같은 관문,
행동마다 다른 도장) 찍을 때마다 불러도 된다. 열거형 경우가 아니라 `.custom` 을 만드는 함수라
`LeeoEvent` 를 빠짐없이 switch 하는 앱도 깨지지 않는다.

## 사용 통계: 결제 여부 (v4.3)

`LeeoStore` 가 구매 권한을 읽을 때마다 결제 표시를 적어 두고, `LeeoUsageReporter` 가 스냅샷마다 저절로 싣는다. **앱이 할 일은 없다.**
허브는 이 값으로 유료 · 무료를 가른다(유료 팬 · 무료 팬). 이것이 없던 버전의 설치는 허브에서 "모름" 이다.

- 셋 가운데 많아야 하나만 켠다: `flag.isPaid`(돈을 내고 샀다) · `flag.isTrial`(무료 체험 중) · `flag.isComped`(돈 없이 열림).
- 돈 없이 열림: 가족 공유 · 무료 코드 · 받은 선물 · 옛 사용자 대우. 응원 · 선물 상품만 산 사람은 결제가 아니다.
- 권한을 한 번도 읽지 않았으면 아무것도 싣지 않는다 — 모르는 것을 무료라고 보내지 않는다.
- 값이 바뀌면(처음 읽음 · 구매 · 만료) 12시간을 기다리지 않고 스냅샷을 바로 다시 보낸다.
- 앱이 `report(metrics:)` 에 같은 이름으로 직접 준 값이 있으면 그것이 이긴다. 자체 스토어 앱은 그렇게 준다.
- 판정은 `LeeoEntitlementFlags.metrics(holdings:openWithoutBuying:)` · `holding(familyShared:isFree:isIntroductory:)` (순수 함수).

## 사용 통계: 하루 한 번 app_open (v3.12)

허브의 DAU·잔존·버전별 안정성 카드는 "그날 `app_open` 이 있었는가"로 센다. 예전엔 앱이 직접
보내야 해서 안 보내는 앱은 드문 이벤트가 있던 날만 잡혔다. 이제 **앱 코드 없이** 나간다.

- `LeeoKit.bootstrap` 을 쓰는 앱: 사용 통계가 켜지는 조건(분석 싱크 있음 + `usageReporting`)에서
  앱이 앞으로 올 때마다(`didBecomeActive`) 오늘 몫을 확인한다. 앱 `init()` 에서는 보내지 않는다
  (백그라운드 실행에서도 불리는 자리라, 연 적 없는 날이 "연 날"로 찍힌다).
- `report()` 를 직접 부르는 앱: `report()` 가 스냅샷 쓰로틀과 상관없이 오늘 몫을 함께 보낸다.
  그러니 `report()` 는 화면에 올라올 때만 부를 것. 며칠씩 켜 두는 앱이면
  `observeAppActivation()` 도 한 번 걸어 두면 날이 바뀐 뒤 돌아온 순간이 잡힌다.
- **하루 한 번 관문 하나.** 앱이 `logEvent("app_open")` 을 따로 불러도 같은 도장
  (리포터의 defaults, `leeo.usage.lastAppOpenAt.<컨테이너>.<appId>`)을 지나므로 두 번 세지 않는다.
  앱 쪽에 있던 자체 쓰로틀은 그대로 둬도 된다(관문이 둘이면 덜 나갈 수는 있어도 더 나가지 않는다).
- 날짜 경계는 24시간 간격이 아니라 **달력 날짜**다. 보내기 전에 도장을 찍고, 실패하면 되돌려 다음 활성화에 다시 시도한다.
- 다른 이벤트처럼 `appVersion` 이 실린다.
- 끄기: Spec 에 `static let sendsDailyAppOpen = false` (또는 `LeeoUsageReporter(config:appName:sendsDailyAppOpen:)`).
  사용자 동의 스위치가 있는 앱은 지금처럼 켜져 있을 때만 `report()` 를 부르면 그대로 지켜진다.
- 판정은 `LeeoUsageReporter.shouldSendDailyAppOpen(lastSent:now:calendar:)` (순수 함수).

## 수익모델과 게이트 (LeeoMonetization)

**"페이월이 필요한가"를 앱마다 다시 판단하지 않는다.** 모델 하나를 고르면 의무가 따라오고,
말이 안 되는 조합은 아예 만들 수 없다.

```swift
static let monetization = LeeoMonetization.freemium(
    LeeoPurchaseConfig(
        productIDs: ["com.Ysoup.MyApp.pro"],
        gate: LeeoGatePolicy(freeLimits: ["memo": 10],   // 무료 10개까지
                             proOnly: ["export"],         // 내보내기는 프로 전용
                             warnWhenRemaining: 2,        // 2개 남으면 미리 알림
                             trial: .days(7))))
```

| 모델 | 페이월 | 복원 | 약관 |
|---|---|---|---|
| `.free` | 없음 (선언 자체가 불가) | — | — |
| `.paidUpfront` | 없음 | — | — |
| `.freemium(_)` | 필요 | 필수 | 선택 |
| `.freemiumSubscription(_)` | 필요 | 필수 | **타입이 강제** |
| `.paidUpfrontSubscription(_)` | 필요 | 필수 | **타입이 강제** |
| `.credits(_)` | 크레딧 상점 | — | — |

`LeeoSubscriptionConfig.termsURL`은 옵셔널이 **아니다** — 구독을 판다고 선언하는 순간
약관 링크 없이는 컴파일되지 않는다. 개인정보 링크는 `legal`에서 자동으로 온다.

게이트 판정은 순수 함수다. 앱이 짜는 코드는 이게 전부:

```swift
switch store.gate.evaluate("memo", current: memos.count) {
case .allowed:                 save()
case .allowedNearLimit(let n): save(); toast("무료 \(n)개 남았어요")
case .blocked(let reason):     showPaywall(reason)   // reason → 페이월 리드 기능
}
```

## 프리플라이트 (LeeoPreflight)

타입으로 못 막는 것을 잡는다. 부트스트랩이 DEBUG에서 자동 실행하고, 테스트에서도 쓴다.

```swift
func testSpecIsSound() {
    XCTAssertTrue(LeeoPreflight.audit(MyAppSpec.self).isReleasable)
}
```

잡아내는 것(일부) — 유료 상품은 파는데 무료 사용자가 페이월에 닿을 경로가 없음(`gate.noPath`) ·
`monetization`과 직접 선언한 `paywall`의 모순 · https 아닌 정책 URL · 계정을 만드는데
삭제 경로 없음 · CloudKit 컨테이너 접두어 오류 · 분석 싱크 없음 · 부트스트랩 미호출.

번역도 본다(v3.66) — 앱 번들에서 서식 칸(`%lld` · `%@`)의 수나 종류가 기준 언어와 다른 줄(`translation.format`, 오류 —
"96 of 5" 처럼 숫자가 엉뚱한 자리에 들어가거나 앱이 죽는다)과, 번역이 빠져 기준 언어로 나오는 줄(`translation.gaps`, 경고)을
언어별로 센다. 번역 원본 언어(한국어 키로 쓴 앱이면 한국어)와 기준 언어의 지역판(en-GB)은 빈칸으로 보지 않는다.

## 완성도 매니페스트 (LeeoManifest)

포트폴리오 완성도 체크리스트 52항목을 코드 선언으로 옮긴 것.
지금까지 소스를 grep해서 **추정**하던 것을 앱이 직접 신고한다.

```swift
static let capabilities = LeeoCapabilities(
    implemented: [.cloudSync, .backupExport, .darkMode, .automatedTests],
    notApplicable: [.pushNotifications: "알림이 필요 없는 단발성 유틸리티"])
```

핵심은 **"안 한 것"과 "안 해도 되는 것"을 섞지 않는 것**이다.
`.notApplicable`은 이유가 필수이고, 선언하지 않은 항목은 `.unknown`으로 남아
"아직 판단하지 않았다"를 정직하게 드러낸다. 완성도 %의 분모에서도 빠진다.

피드백·리뷰요청·정책 링크·결제 안정성·App Store 등록처럼 **계약만 보면 아는 항목은
LeeoKit이 자동으로 채운다** — 앱이 적을 필요가 없다. 앱이 명시한 값이 항상 우선한다.

```swift
let manifest = LeeoManifest(spec: MyAppSpec.self)
manifest.completeness        // 42  (판정된 항목 대비 충족률)
manifest.unknownCount        // 18  (이 숫자가 0이 되면 점검 완료)
try manifest.jsonString()    // 포트폴리오 탐색기가 읽는 JSON
manifest.summaryLines        // 콘솔 요약
```

## 분석 (LeeoAnalytics)

SDK를 넣지 않는다. **이벤트 규약과 발화 지점만** 공용화하고 전송은 앱이 고른다.

```swift
static let analytics: any LeeoAnalytics = LeeoUsageAnalytics(spec: MyAppSpec.self)
// 또는 LeeoConsoleAnalytics() / LeeoNoopAnalytics()(기본) / 직접 구현
```

싱크만 꽂으면 `paywall_shown → purchase_started → purchase_completed` 퍼널이
앱 코드 한 줄 없이 생긴다. LeeoKit 내부 컴포넌트가 스스로 발화한다.

## 피드백 시스템

사용자 피드백을 CloudKit Public DB로 접수하고, 개발자는 앱 내 인박스에서 확인·완료 처리한다.
클립키보드에서 검증된 구현을 그대로 이식 (제출 + 이메일 폴백 + 인박스 + 푸시 알림 구독).

```swift
// 설정 화면 List 안에 — 이 한 줄이면 끝
Section("지원") {
    LeeoSupportSection<MyAppSpec>(showInbox: masterModeEnabled)
}

// 또는 개별 화면 사용
LeeoFeedbackView<MyAppSpec>()          // 제출 화면
LeeoFeedbackInboxView<MyAppSpec>()     // 개발자 인박스
```

- 앱 테마 주입(선택): `.leeoStyle(LeeoStyle(accent: ..., bg: ...))` — 없으면 시스템 색
- 유형 구성/초기값(선택): `LeeoFeedbackView<Spec>(types: [.improvement, .bug, .feature, .other], initialType: .improvement)`
- 회신 연락처(선택): `showsContactFields: true, initialContactName:, initialContactEmail:` — 비어 있으면 서버 필드 미기록
- 다국어(ko/en/ja)는 패키지에 내장
- CloudKit Dashboard 설정(앱별 1회)은 `LeeoFeedbackService.swift` 상단 주석 참고
- 여러 앱이 컨테이너 하나를 공유하는 피드백 허브는 `LeeoFeedbackConfig(appIdentifier:)`로 지원
  (Production 스키마에 appId 필드 배포 필요)

### 무엇을 묻는가 (v3.9)

한 줄만 오는 피드백("왜 오늘은 미리 준비된 답변을 만들 수 없나요?")은 재현할 수가 없다.
그래서 유형마다 칸을 나눠 묻는다. 답은 꼬리표를 붙여 **한 글로 조립**해 기존 `message`
필드에 담으므로, 받는 화면·메일 폴백·스키마는 그대로다(`LeeoFeedbackComposer`).

| 유형 | 묻는 것 |
| --- | --- |
| 버그 신고 | 언제·무엇을 하다가(필수) · 어떤 일이 일어났는지(필수) · 원래 기대한 결과(선택) |
| 기능 제안 | 어떤 기능(필수) · 어떤 상황에서 쓸 것 같은지(필수) |
| 개선 제안 | 어떤 점이 불편했는지(필수) · 그때 무엇을 하고 있었는지(필수) |
| 사용 방법 문의 · 기타 | 예전처럼 자유 입력 하나 |

필수 칸이 비면 보내기가 잠긴다. 유형을 옮겨 다녀도 적어 둔 답은 지워지지 않고,
보낼 때는 **그 유형의 칸만** 나간다.

### 피드백 사진 (v3.9, v3.75 부터 기본으로 켜짐)

```swift
static let feedback = LeeoFeedbackConfig(
    containerIdentifier: "iCloud.com.example.MyApp",
    acceptsScreenshots: false  // 사진을 받지 않을 앱만. 기본 true (v3.75 전에는 false)
)
```

- **모든 유형**(버그 · 기능 제안 · 개선 제안 · 문의 · 기타)에 사진 칸이 뜬다(v3.75 — 전에는 버그 · 제안만). 최대 3장, 긴 변 1400px JPEG 로 줄여 올린다
- 사진 필드(`screenshot1~3`)가 없는 컨테이너라도 글은 간다 — 사진만 빼고 한 번 더 보낸다. 그래서 기본을 켰다
- 인박스가 썸네일로 보여 준다(`FeedbackRecord.screenshotURLs`)
- 메일 폴백은 첨부로 함께 가고, mailto 폴백은 못 보내므로 본문에 그 사실을 적는다
- ⚠️ **켜기 전에** Dashboard 에 `screenshot1` · `screenshot2` · `screenshot3` (Asset) 필드를
  만들고 Production 으로 배포할 것. 없는 필드로 저장하면 레코드가 통째로 거부된다
  (사진을 안 붙인 제출은 그 필드를 쓰지 않으므로 켜 두어도 예전 스키마에서 깨지지 않는다)

## 리뷰 요청 · 만족도 프롬프트

좋은 인상일 때만 App Store 리뷰를 유도하고, 불편한 사용자는 별점 대신 피드백으로 흡수한다.

```swift
// 1) 앱 시작 시 사용량 기록 (1회)
LeeoEngagement.shared.registerLaunch()

// 2) 저장/완료/공유 등 "만족했을 법한" 행동 뒤에
LeeoEngagement.shared.registerSignificantEvent()

// 3) 루트 화면에 한 줄 — 조건이 맞으면 스스로 "즐겁게 쓰고 계신가요?"를 물어본다
//    만족 → 시스템 리뷰 요청 / 아쉬움 → 피드백 화면
RootView()
    .leeoSatisfactionCheck(MyAppSpec.self)
```

- 노출 조건은 `LeeoReviewPolicy` (기본: 실행 3회·설치 2일·긍정행동 1회↑, 버전당 1회, 120일 쿨다운)
- "나중에"·답 없이 닫음은 답으로 치지 않는다. 버전·쿨다운 대신 7일 + 새 긍정행동 1회 뒤 다시 묻고,
  한 버전에서 3번 미루면 그 버전엔 더 묻지 않는다 (`laterDays` · `maxLaterPerVersion`)
- 묻는 때는 앱을 켠 직후보다 **해낸 직후**가 낫다 — 그 자리에서 `shouldRequest` 를 보고 바인딩을 켠다
- 직접 제어: `.leeoReviewGate(MyAppSpec.self, isPresented: $flag)`
- 시스템 프롬프트만 바로: `LeeoReviewRequest.requestIfAppropriate { requestReview() }`
  (SwiftUI `@Environment(\.requestReview)`)
- 설정의 `LeeoSupportSection`에는 **"리뷰 남기기"** 행이 자동 포함된다
  (`MyAppSpec.appStoreID` 지정 시 작성 페이지 딥링크, 없으면 시스템 평점 프롬프트)
- App Store ID(선택): `LeeoAppSpec`에 `static let appStoreID: String? = "1234567890"`

## 설정 화면의 공통 시스템 (LeeoSettingsList · LeeoPlanSection, v4.0) — 어느 앱을 열어도 같은 자리에 같은 줄

칸 순서 · 줄 순서 · 문구 · 심볼은 LeeoKit 이 정하고, 앱은 고유 설정만 끼운다.

| 칸 | 줄 | 누가 그리나 |
|---|---|---|
| 요금제와 응원 | 지금 쓰는 요금제 · 올리기 · 개발자 응원하기 · 선물하기 | `LeeoPlanSection` (무료 앱은 `LeeoCheerSection` 한 줄) |
| 앱 고유 설정 | 그 앱만의 설정 | 앱 |
| 지원 | 피드백 보내기 · 리뷰 남기기 · 앞으로 만들 기능 · 친구에게 소개하기 | `LeeoSupportSections` |
| 정보 | Siri와 단축어 · 함께 쓰는 앱 · 내 데이터는 어디에 · 약관 · 백업 · 버전 | `LeeoSupportSections` |

```swift
LeeoSettingsList(MyAppSpec.self) {
    LeeoPlanSection<MyAppSpec>(tiers: ["Plus", "Pro"], plan: plans.tier.plan,   // 무료면 nil
                               tipJar: plans.tipJar, gifts: plans.store.gifts) {
        PaywallView()                                    // 요금제 화면
    } manage: {
        if plans.subscription != nil { Button("구독 관리") { managing = true } }   // 내 회원 카드 아래에 선다
    }
} content: {
    Section("알림") { … }                                 // 그 앱만의 설정
}

// 요금제가 없는 무료 앱
LeeoSettingsList(MyAppSpec.self) { LeeoCheerSection<MyAppSpec>(tipJar: tipJar) } content: { … }
```

- 설정을 `Form` 이나 자체 틀로 그리는 앱은 뼈대 대신 칸만 쓴다: `LeeoPlanSection` … 앱의 칸 … `LeeoSupportSections<MyAppSpec>()`.
- 요금제 칸은 네 줄까지다. **구독 관리 · 평생으로 바꾸기는 내 회원 카드 안(`manage`)**, **구매 복원 · 코드 사용은 요금제 화면 아래**에 있다. 설정에 따로 두지 않는다.
- 올리기 줄의 글은 `tiers` 와 지금 등급으로 정해진다: 무료 "Plus · Pro 보기", 중간 "Pro로 올리기", 맨 위는 줄이 없다.
- 선물하기 줄은 `LeeoGiftLink<MyAppSpec>(gifts:)` — 앱마다 베껴 쓰던 `GiftLink` 를 대신한다.
- 앱 고유 설정에서 누르는 줄(`Button` · `Link` · `ShareLink`)의 이름표는 `LeeoRowLabel("가져오기", systemImage: "…")` 을 쓴다(v4.2). 글은 검정, 심볼만 앱 색 — `Label` 을 그대로 두면 글까지 앱 색이 되어 다른 줄과 갈린다.
- 앞으로 만들 기능 화면의 "이런 기능이 있으면 좋겠어요" 는 의견 창을 스스로 연다(v4.2). 앱마다 두던 `RoadmapScreen` 껍데기는 지우고 `LeeoRoadmapView<MyAppSpec>()` 를 쓴다.
- 한 문장 의견(`LeeoVoice`)은 보기를 먼저 보이고 글은 덧붙이게 한다(v4.3). 고른 것은 의견 글에 `고른 것: <id>` 줄로 간다. 인터뷰 설문에도 `LeeoInterviewConfig.useChoices` 로 앱의 보기를 줄 수 있다 — `id` 는 바꾸지 않고, `title` 은 앱의 번역으로 넘긴다.
- `LeeoSupportSection` 은 그대로 쓸 수 있다(`part: .all`). 두 칸으로 나눈 쪽은 앞으로 만들 기능 · 친구에게 소개하기를 스스로 달므로, 옮길 때 앱이 따로 달던 두 줄을 지운다.

- **앱이 넣는 단추 줄**에는 `.leeoSettingsRow()` 를 붙인다(v4.4). 맥에서 단추 테두리 없이 다른 줄과 같은 모양이 된다. 다른 플랫폼에서는 아무 일도 하지 않는다.

### 요금제 화면의 사다리 (LeeoPriceLadder)

`LeeoPaywallView` 는 월 → 연 → 평생을 언제나 이 차례로 세우고 연을 처음 골라 둔다. 줄마다 바로 윗줄보다 얼마나 이득인지를 **App Store 가 준 실제 값으로** 적는다.

| 줄 | 적는 말 |
|---|---|
| 월 | 1년이면 ₩39,600 |
| 연 | 월 ₩642꼴 · 월 구독 2.3달 치 값, `80% 할인` 딱지, ₩39,600 을 긋는다 |
| 평생 | 연 구독 2.2년 치 값 · 3년째부터 ₩0, `한 번만` 딱지 |

- 주 구독처럼 사다리 밖의 기간은 '다른 기간 보기' 안에 선다. 상품은 그대로 판다.
- 할인이 5% 미만이거나 평생이 연의 1배 이하 · 5배 초과면 그 말은 서지 않는다. 값이 뒤집히면(`isInverted`) DEBUG 빌드가 콘솔에 알린다.

### 결제 화면의 단추와 안내 글 (v4.7)

- 사는 단추는 본문 위에 겹치지 않고 아래에 제 자리를 갖는다. 기능 그림은 고를 줄이 첫 화면에 다 들어오도록 스스로 낮아진다(그림은 잘리지 않고 통째로 줄어든다).
- 한도에 막힌 사람에게 돈을 내지 않고 계속 쓰는 길은 `note:` 로, 첫 해 할인 같은 덧붙임은 `planNote:` 로 넘긴다. 요금 바로 위와 바로 아래, 스크롤 안에 선다.
  `safeAreaInset` 으로 화면 위아래에 띠를 붙이지 않는다. 띠가 요금 줄의 자리를 빼앗는다.
- 공통 화면의 글자는 모두 `.body` 이상이다. 덜 중요한 글은 크기가 아니라 색으로 물러난다.

```swift
LeeoPaywallView<MyAppSpec>(leadFeature: lead, note: "다른 사람이 만든 그룹에 참여하는 건 계속 무료예요.")
```

## 저장소를 열지 못한 날 (LeeoStoreFallback, v4.4) — 죽지 않고 이번 실행만 메모리에서

SwiftData 저장소를 못 열었을 때 `fatalError` 로 죽으면 그 사용자는 켤 때마다 죽고, 앱을 지우다 기록까지 잃는다.
디스크의 기록은 건드리지 않고 이번 실행만 메모리에서 열고, 지금 적는 것은 저장되지 않는다고 한 번 알린다.

```swift
do { return try ModelContainer(for: schema, configurations: configuration) }
catch { return LeeoStoreFallback.memoryContainer(schema: schema, after: error) }

WindowGroup { RootView().leeoStoreFallbackNotice() }
```

- 임시로 열린 날에는 빈 저장소를 백업하거나 알림을 정리하지 않는다: `guard !LeeoStoreFallback.isActive else { return }`.
- 임시 저장소를 앱이 직접 여는 경우는 `LeeoStoreFallback.markActive()`. 문구는 24개 언어로 들어 있다.

## 상태 표시 (LeeoStatus, v4.0) — 불러오는 중 · 비어 있음 · 실패 · 오프라인

화면의 한 구역이 내용 대신 보여 주는 것. 문구 · 모양 · 다시 시도 단추는 LeeoKit 이 그린다 —
앱마다 "불러오는 중...", "네트워크 연결을 확인해주세요" 를 따로 쓰지 않는다.

```swift
@State private var status: LeeoStatus? = .loading()

List { … }
    .leeoStatus(status, retry: { await load() })      // nil 이면 내용 그대로

func load() async {
    do {
        items = try await fetch()
        status = items.isEmpty ? .empty(title: "아직 기록이 없어요", message: "첫 기록을 남겨 보세요") : nil
    } catch {
        status = LeeoStatus(error: error)              // 인터넷이 없어 난 오류는 스스로 .offline
    }
}
```

- 상태는 넷: `.loading("…")` · `.empty(title:message:symbol:)` · `.failed("…")` · `.offline`. 글을 비우면 공통 문구가 선다.
- **오프라인은 스스로 안다.** 인터넷이 끊겨 있으면 `.failed` 도 "인터넷에 연결되어 있지 않아요 · 연결되면 다시 불러올게요" 로
  보이고, 이어지는 순간 `retry` 를 스스로 부른다. [다시 시도] 는 끊겨 있어도 그대로 둔다(판정이 틀렸을 때의 길).
- 내용은 지우지 않고 가려 둔다 — 내용에 붙인 `.task { await load() }` 가 그대로 돌고, 스크롤 위치가 남는다.
- 비어 있음의 글은 앱마다 다르므로 앱이 준다(앱의 번역 파일에). 나머지 문구는 24개 언어로 들어 있다.
- 좁은 자리(목록의 한 줄 · 카드 안)는 `LeeoStatusView(status, layout: .row, retry:)`.
- 알림창으로 알리는 오류는 `.leeoErrorAlert($errorMessage, retry:)` — 제목 "문제가 생겼어요", [다시 시도] · [확인].
- 인터넷 상태만 필요하면 `LeeoNetwork.shared.isOnline`(알기 전까지는 이어진 것으로 본다).
- 시스템 오류 글(`localizedDescription`)은 보이지 않는다. 사용자에게 보일 글이 있으면 `.failed("…")` 로 직접 준다.

## 페이월 · 인앱 결제 (StoreKit 2)

앱마다 결제 코드를 새로 짜지 않는다. 계약에 상품 ID만 채우면 로드·구매·복원·권한 판정은
`LeeoStore`가, 화면은 `LeeoPaywallView`가 담당한다. 트랜잭션 갱신(환불·가족 공유·타기기 구매)은
백그라운드 리스너가 자동 반영한다.

```swift
// 1) 계약에 수익모델 선언 — LeeoPaywallConfig 는 여기서 자동으로 유도된다
enum MyAppSpec: LeeoAppSpec {
    static let appName = "MyApp"
    static let developerEmail = "leeo@kakao.com"
    static let feedback = LeeoFeedbackConfig(containerIdentifier: "iCloud.com.Ysoup.MyApp")
    static let legal = LeeoLegalConfig(privacyURL: privacyURL, supportURL: supportURL)
    static let monetization = LeeoMonetization.freemiumSubscription(
        LeeoSubscriptionConfig(
            productIDs: ["com.Ysoup.MyApp.pro.monthly", "com.Ysoup.MyApp.pro.yearly"],
            termsURL: URL(string: "https://ysoup.io/terms")!,
            gate: LeeoGatePolicy(proOnly: ["cloudSync"])))
}

// 2) 페이월을 시트로 — 이 한 줄. 구매/복원 성공 시 자동으로 닫힌다
SomeView()
    .leeoPaywallSheet(MyAppSpec.self, isPresented: $showPaywall,
                      features: ["광고 제거", "무제한 저장", "프리미엄 테마"])

// 3) 권한을 앱 전역에서 관찰하려면 스토어를 한 번 만들어 주입
@StateObject private var store = LeeoStore(config: MyAppSpec.paywall!)
WindowGroup { RootView().environmentObject(store) }
// 어디서든:  if store.hasPro { ... } else { showPaywall = true }
```

- 화면은 `.leeoStyle(...)`로 앱 테마 룩 주입 (없으면 시스템 색)
- 구독 상품은 가격 옆에 "월/년" 기간이 자동 표기, 상품 카드 순서 = `productIDs` 순서
- `entitlementIDs`로 "판매는 안 하지만 권한만 인정할" ID를 따로 지정 가능 (기본: 판매 상품 전체)
- 다국어는 패키지에 내장 (패키지에 없는 언어의 기기는 영어로 떨어진다 → [다국어](#다국어))
- 테스트는 Xcode의 `.storekit` Configuration 또는 샌드박스 계정으로 확인
- `store.gate` 로 "지금 페이월을 띄워야 하나"를 판정한다 (위 [수익모델과 게이트](#수익모델과-게이트-leeomonetization))

## 팁 (LeeoTipJar, v3.25 · 응원 단계 v3.29)

고마운 사람이 **소모성 팁**(작은 것부터 셋 이상)을 낼 수 있다. 기능은 열지 않는다.

```swift
// 유료 등급이 있는 앱: 계약에 한 줄 (LeeoStore 가 상품·결제를 맡는다)
.freemium(LeeoPurchaseConfig(productIDs: [...], tipJar: LeeoTipJarConfig(productIDs: [small, medium, large])))

// 무료 앱: 엔진을 직접 두고 앱을 열 때 한 번 시작한다
static let tipJar = LeeoTipJar(config: LeeoTipJarConfig(productIDs: [small, medium, large]))
.task { await MyApp.tipJar.startStandalone() }

// 설정 줄 · 고마운 순간의 부탁 카드
LeeoTipJarLink<MyAppSpec>(tipJar: tipJar)
LeeoTipAskSlot<MyAppSpec>(tipJar: tipJar, reached: MyTipMoments.reachedNow)

// 카드 대신 창으로(v3.32). 첫 화면에 한 줄, 창 안에서 바로 팁을 낸다
.leeoTipAsk(tipJar: tipJar, when: hasEverything) { MyTipMoments.reachedNow }
// 저절로 뜨는 창을 한 번에 하나로 묶는 앱이면 띄우기 직전에 자리를 쥔다
.leeoTipAsk(tipJar: tipJar, when: hasEverything, canPresent: { MyLaunchGate.claim("tipAsk") }) { ... }
```

- 부탁은 그 사람이 앱으로 얻은 것이 숫자로 보이는 순간에만, 드물게 한다(`LeeoTipAskPolicy`: 물으면 60일, 낸 사람은 180일, '다음에' 세 번이면 끝, '앞으로 이 메시지 보지 않기' 를 누르면 바로 끝).
- 유료 등급이 있는 앱은 이미 다 가진 사람에게만 부탁한다.
- 팁 상품을 `productIDs` · `entitlementIDs` 에 넣지 않는다(사전 점검 `tip.sellsPro`).
- **고마운 사람들(v3.27).** `LeeoTipJarConfig(productIDs:thanksPage:)` 에 앱 소개 페이지의 자리
  (`https://m1zz.github.io/MyApp/#leeo-thanks`)를 주면, 한 번이라도 낸 사람에게 팁 화면에서 '이름 보내기'(개발자 메일,
  이름 · 주문 번호 칸을 미리 채움)와 '고마운 사람들 보기'를 보여 준다. 이름은 app-portfolio 의 `docs/thanks.json` 에
  손으로 올리고, 소개 페이지는 `thanks.js` 위젯이 그린다. 주지 않으면 그 칸은 없다.
- **응원 단계와 보상(v3.29).** 팁은 점수로 쌓인다 — 작은 칸 1 · 중간 3 · 큰 10점, **리이오의 모든 앱 점수를 합친다**.
  응원자(처음 한 번): 후원자 배지 · 고마운 사람들 / 단골(10점): 후원자 전용 아이콘 · 다음 기능에 한 표(로드맵을 담은 메일) /
  후견인(30점): 베타 초대. 기능은 열지 않는다. 낸 직후 감사 카드에 개발자의 짧은 편지가 붙고, 팁 화면에 단계 사다리가 늘 보인다.
- **한 마디(v3.63).** 낸 직후 감사 카드에서 개발자에게 한 마디를 남길 수 있다(안 적어도 된다 — 결제 전에는 묻지 않는다).
  피드백과 같은 길로 가고 종류는 `tip` 이라 허브 할 일에 "응원 한 마디" 로 뜬다. 앱이 할 일은 없다.
  - 기록은 결제마다 한 줄(번들 · 결제 번호 · 점수)의 장부. `Spec.feedback.containerIdentifier` 의 **개인** DB 기록 하나
    (`LeeoSupporter` / `supporter`)로 기기와 앱을 넘어 합친다. 앱에 새 권한은 필요 없다.
    ⚠️ CloudKit 콘솔에서 `LeeoSupporter` 기록 종류를 운영 스키마로 내보내야 출시 빌드가 올린다(그 전에는 이 기기 점수만).
  - 장부 전에 센 팁은 1점씩 옮긴다. 앱이 따로 세던 옛 후원은 `tipJar.adoptLegacyTips(count)` 로 한 번만 옮긴다.
  - 보상 자리: `LeeoTipJarConfig(..., supporterIcon: "SupporterIcon", betaURL: 공개 TestFlight 링크)`. 아이콘이 없으면 그 버튼이 없고,
    베타 링크가 없으면 베타 신청 메일을 쓴다.
  - 배지: `LeeoTipJarLink` 줄에 이미 들어 있다. 팁 줄을 직접 그리는 앱은 `LeeoSupporterBadge(tipJar:)` 를 붙인다.
  - 무료로 쓰다 후원한 사람에게는 업그레이드 배너를 `tipJar.tippedRecently(days: 30)` 동안 쉰다.

## 친구에게 소개하기 (LeeoShareAppLink, v3.24)

설정의 지원 칸에 모든 앱이 둔다. App Store 링크를 공유 시트로 보내고, 링크에 `ct=<앱>-friend` 가 붙어
친구가 데려온 설치를 App Store Connect ▸ 분석 ▸ 캠페인에서 센다.

```swift
// 설정에서 한 줄. Spec.appStoreID 가 없으면(아직 안 나온 앱) 줄을 그리지 않는다.
LeeoShareAppLink<MyAppSpec>()
```

- 문구(`LeeoShareText`)는 패키지 카탈로그에 23개 언어로 들어 있다. 앱 카탈로그에 다시 적지 않는다.
- 유료 기능이 있는 앱도 둔다. Pro 선물(`LeeoGiftConfig`)은 사서 주는 것이고, 이것은 그냥 알려 주는 것이다.

## 공유 창 맨 앞에 두기 (LeeoShareFavoriteRow, v3.100)

공유 확장(`com.apple.share-services`)이 있는 앱은 다른 앱의 공유 창에서 앱 줄 끝에 묻힌다. 순서는 사용자만 바꿀 수 있어서,
더 보기 → 편집 → 즐겨찾기 맨 위로 가는 길을 보여 주고 공유 창을 바로 열어 준다. AirDrop 은 늘 맨 앞이다.

- 앱에 공유 확장이 묶여 있으면 `LeeoSupportSection` 에 줄이 **저절로** 선다. 앱이 할 일은 LeeoKit 을 올리는 것뿐이다.
- 지원 칸을 직접 그리는 앱은 설정에 `LeeoShareFavoriteRow()` 한 줄. 확장이 없는 앱에서는 아무것도 그리지 않는다.
- 이름은 앱의 `CFBundleDisplayName` 을 쓴다. 확장 이름이 따로 있어도 공유 창에는 앱 이름이 보인다. 아이폰 · 아이패드에서만 보인다.

## 공유 카드 틀 (LeeoShareCard, v3.92)

앱이 굽는 공유 그림(문장 · 초대 · 기록 카드)을 감싸, 아래에 조용한 띠(둥근 앱 아이콘 · 앱 이름 ·
"App Store에서 받기" · QR)를 붙인다. 카드 안의 자기 브랜드 줄(앱 이름 글자 · "앱스토어에서 검색")은 뺀다.
QR 링크에는 `ct=<앱>-card` 가 붙는다.

```swift
let image = LeeoShareCard(spec: MyAppSpec.self, shape: .post,       // .post 4:5 · .story 9:16 · .square · .fit
                          colorScheme: .dark, locale: cardLocale) {  // 화면 밖에서 구우니 다크 · 언어를 값으로
    MyCardBody(...)
}.image()                                                            // 1080 폭, scale ≥ 3
LeeoShareCardLink(image: image!, title: "…", appName: MyAppSpec.displayName,
                  appStoreID: MyAppSpec.appStoreID) { Label("공유", systemImage: "square.and.arrow.up") }
```

- 본문에 이미 QR(초대 링크)이 있으면 `showsQR: false` — 띠엔 아이콘 · 이름만.
- 비율이 정해진 카드의 본문 높이는 `LeeoShareCardShape.post.bodyHeight!` (띠를 뺀 높이). 길이가 들쭉날쭉한
  본문(문장 카드)은 `.fit` 에 `.frame(minHeight: bodyHeight)` 를 주면 짧을 땐 4:5, 길면 길어진다.
- `locale` 을 안 주면 앱이 지금 보이는 언어로 띠를 쓴다.
- `LeeoShareCardLink` 는 `SharePreview` 와 꼬리표 붙은 App Store 주소가 든 글을 함께 보낸다.
  `UIActivityViewController` 를 쓰는 앱은 `LeeoShareCardText.shareMessage(appName:appStoreID:)` 를 글로 넣는다.

## 내 데이터는 어디에 (LeeoDataPromise, v3.41)

리이오의 앱이 하는 약속을 한 화면에 — **내가 만든 것은 이 기기와 내 iCloud 에만.** 모든 앱이 같은 모양이라
사용자가 "이 개발자의 앱은 다 이렇다" 를 알게 된다.

```swift
// 설정 행은 LeeoSupportSection 이 저절로 단다 (v3.90). 지원 칸을 직접 그리는 앱만 한 줄
LeeoDataPromiseLink<MyAppSpec>()   // 이미 따로 둔 앱은 LeeoSupportSection(showDataPromise: false)

// Spec — 이 기기에만 있는 것 · 내 iCloud 에 가는 것(백업은 금고가 iCloud 를 쓰면 저절로)
static let dataPromise = LeeoDataPromise(onDevice: ["장표 · 녹음 · 받아쓴 글"],
                                         inICloud: ["발표 동기화 (켰을 때)"],
                                         worksOffline: true)
```

세 겹이다.
1. **어디에 있나** — 이 기기에만 · 내 iCloud에만 · 개발자의 부탁 · 없는 것.
2. **개발자의 부탁 스위치** (`LeeoImprovementData.isOn`, 처음엔 켜짐). 끄면 `LeeoUsageReporter` · `LeeoDiagnostics` 가
   **정말로 보내지 않는다**. 사용자가 직접 보내는 의견과는 따로다.
3. **직접 확인하기** — iOS 앱 개인정보 보호 리포트, `worksOffline` 이면 비행기 모드 한 줄.

- ⚠️ '이 기기에만' 칸은 앱이 `onDevice` 를 적었을 때만 선다. 적지 않은 앱에 대신 말해 주지 않는다 — iCloud 로 맞추는 앱에서는 거짓이 된다.
- ⚠️ 사용자에게 보이는 말에 **'통계' 를 쓰지 않는다.** 개발자가 앱을 고치려고 부탁하는 데이터다.
- ⚠️ 개발자에게 무언가를 새로 보내는 코드는 이 스위치를 지나게 하고, '개발자의 부탁' 설명에 그것을 적는다.

### 개인정보 처리방침의 공용 절 (`scripts/privacy/`)

LeeoKit 이 개발자에게 보내는 것은 앱마다 따로 적지 않는다. 문구는 `scripts/privacy/strings.py` 한 곳(24개 언어)에 있고,
각 앱의 방침 쪽에 '개발자에게 보내는 정보' 절로 똑같이 들어간다.

```sh
python3 scripts/privacy/sync.py <앱 레포>           # 넣기 · 새로 고치기 (--mode kit | own | feedback)
python3 scripts/privacy/sync.py --check <앱 레포>…  # 틀과 다른 쪽이 있으면 끝 코드 1
```

방침 쪽을 스크립트로 다시 만드는 앱(실수100 · 달빛 오락실 · 질문노트 · 햇빛바라기 · 이어생각 · 일본길찾기 · 한땀 · 클립키보드)은
**다시 만든 뒤 `sync.py` 를 한 번 더 돌린다** — 공용 절이 지워질 수 있다.

**무언가를 새로 보내는 코드를 넣으면** 이 화면의 문구, `strings.py`, `LABELS.md`(App Store 라벨 답안)를 함께 고치고 모든 앱에 다시 돌린다.

## 함께 쓰는 앱 (LeeoFamily)

내가 만든 앱들이 **서로를 소개한다.** 목록·문구·이야기는 `LeeoFamilyCatalog` 한 곳에만 있어서,
앱을 새로 내면 LeeoKit 만 올려도 나머지 앱들이 그 앱을 소개하기 시작한다.

- **모든 앱에 저절로 있다** (v3.87): `LeeoSupportSection` 이 "함께 쓰는 앱" 줄을 단다. 설정의 다른 곳에
  `LeeoFamilySettingsRow` 를 따로 둔 앱은 `LeeoSupportSection<Spec>(showFamily: false)` 로 한 번만 나오게 한다.
- **내가 낸 앱 전부가 보인다** (v3.87): 긴 소개 · 이야기가 있는 카탈로그 앱 아래에, `family-apps.json` 의 나머지 앱이
  그 나라 App Store 이름 · 아이콘으로 선다(`LeeoFamilyStoreApps`). 앱을 새로 내면 JSON 에 한 줄이면 된다.
  그 나라 스토어에 없는 앱은 보이지 않는다.

```swift
// 설정 List/Form 안에 한 줄
Section {
    LeeoFamilySettingsRow<MyAppSpec>()
        .leeoStyle(theme.leeoStyle)   // 앱 룩을 입힐 때
}
```

화면이 지키는 것 셋 -

1. **자기 자신은 안 보인다.** 이미 쓰고 있는 앱을 권하면 그건 그냥 광고다.
   판정은 `LeeoAppSpec.familyID` → 없으면 `appStoreID` 대조. 둘 다 없으면 아무것도 못 뺀다.
2. **이야기가 먼저, 목록이 나중.** "이런 앱도 있어요"는 아무도 안 누른다. 그래서 화면 맨 위는
   **지금 쓰는 앱이 등장하는 장면**(`LeeoFamilySynergy`)이고, 앱 카드는 그 아래에 있다.
   각 이야기는 장면 한 줄 + 앱이 하나씩 들어오는 세 박자 + 무엇이 달라졌는지 한 줄이다.
3. **못 받는 것은 못 받는다고 말한다.** 아이폰에서 맥 앱 카드는 그렇게 표시되고,
   지금 기기에서 받을 수 있는 앱이 목록 앞에 선다.
4. **짝은 맨 앞에 선다.** 한 짝으로 만든 앱(아이폰 앱 ↔ 맥 앱)은 계약에 적어 두면 이야기보다도
   먼저, "이 앱과 짝인 앱"으로 따로 선다. 지금 기기에서 못 받는 앱이어도 그렇다.

```swift
static let familyID: String? = "rainbow-ios"
static let familyFeatured = ["rainbow-mac"]   // 권할 순서대로. 없는 id·자기 자신은 조용히 빠진다
```

앱 하나는 목적(`purpose`)·대상(`forWhom`)·상황(`moments`)을 갖는다. 기능 나열이 아니라
"내 상황에 맞나"를 사람이 판단할 근거다.

```swift
LeeoFamilyApp(id: "rereminder", name: "두번알림", appStoreID: "6752551268",
              platforms: [.iPhone, .watch], symbol: "bell.badge", tintHex: "5E5CE6",
              tagline: ..., purpose: ..., forWhom: [...], moments: [...])

LeeoFamilySynergy(id: "apply-day", appIDs: ["rainbow-ios", "clipkeyboard", "rereminder"],
                  title: ..., scene: ..., beats: [...], payoff: ...)
```

- ⚠️ `name` 은 **그 언어의 스토어에 실제로 올라간 이름**이다. 한국어 목록만 있는 앱은 어느 언어에서도
  한국어 이름 그대로 둔다. 옮겨 적으면 사용자가 스토어에서 그 앱을 못 찾는다.
- ⚠️ `appStoreID` 는 손으로 적는 값이라 오타가 조용히 산다. 새 앱을 넣을 때 실제 ID 를 확인한다:
  `curl "https://itunes.apple.com/lookup?bundleId=<번들ID>"`
- ⚠️ 카드에는 **실제 앱 아이콘**이 선다. 각 앱 레포의 AppIcon 원본을 192px PNG 로 줄여
  `LeeoFamilyIconData` 에 base64 상수로 박아 둔다(리소스 번들을 거치지 않는다).
  앱을 넣으면 `scripts/embed_family_icons.py` 의 `SOURCES` 에 한 줄 더하고 스크립트를 돌린다.
  아이콘이 없으면 `symbol`·`tintHex` 로 그린 자리표시로 물러난다.
- 카탈로그의 무결성(죽은 앱 참조·중복 id·어디에도 안 나오는 앱·자기 광고·빠진 아이콘)은
  `LeeoFamilyTests` 가 지킨다. 앱을 추가하면 테스트가 먼저 알려 준다.
- 수집하는 것 없음. 누르면 App Store 가 열릴 뿐이다.

## 앱 사이로 일을 넘기기 (LeeoAppHandoff)

"이 일은 내 다른 앱이 더 잘한다" 일 때 그 앱으로 **값을 들고** 넘어간다. 소개(`LeeoFamily`)가
"이런 앱도 있어요" 라면, 넘기기는 "지금 이걸 그 앱에서 하세요" 다.

```swift
// 보내는 앱 — 깔렸으면 그 앱, 아니면 App Clip(그 동작을 받으면) 또는 App Store 시트
LeeoHandoffButton(.rereminderTimer(minutes: 10, title: memo.title), title: "10분 뒤 다시 알림")

// 받는 앱
.onOpenURL { url in
    guard let request = LeeoHandoffRequest(url: url, for: .rereminder) else { return }
    startTimer(minutes: request.int("minutes") ?? 10, title: request.parameters["title"])
}
```

- 받는 앱 · 동작은 `LeeoHandoffTarget.all` 에 적는다. 이름 · App Store ID · 아이콘은 `LeeoFamilyCatalog` 에서 온다.
  **받는 앱이 그 동작을 읽게 된 버전을 낸 뒤에** 더한다 — 옛 버전은 앱만 열리고 값을 버린다.
- 깔렸는지 알려면 보내는 앱 Info.plist 의 `LSApplicationQueriesSchemes` 에 받는 앱 스킴을 적는다(두번알림: `com.xa.toki`).
- 키보드 · 공유 확장에서는 다른 앱을 열 수 없다. 본 앱 화면 · 알림 · 위젯에서 쓴다.
- 보내는 앱은 받는 앱 없이도 제 기능을 해야 한다(심사).
- 이벤트: 보낼 때 `handoff_sent`(to · action · route = app/clip/store), 받을 때 `handoff_received`(action · from).

## 선물: App Store 오퍼 코드 링크

LeeoKit 이 만든 코드로 Pro 를 여는 것은 심사 3.1.1 리젝 사유라, 선물은 App Store 오퍼 코드로 주고받는다.

- 받기: `LeeoGiftRedeemView` 는 "App Store 코드 넣기" 단추 하나 — `offerCodeRedemption` 시트. 설정 줄은 `gift.canRedeem` 으로 띄운다.
- 보내기(`LeeoGiftConfig(sellsGifts: true)`, 기본 꺼짐): 소모성 선물 상품을 사면 공개 DB 의 오퍼 코드 묶음에서 한 장을 가져와 `https://apps.apple.com/redeem?ctx=offercodes&id=<앱 ID>&code=<코드>` 링크로 공유한다. 받는 사람은 링크를 누르고 "사용" 한 번. 설정 줄은 `gift.isAvailable` 로 띄운다.
- 묶음은 FeedbackHub(인앱 구입 화면의 "선물 코드 묶음")에서 앱마다 100장까지 채운다. App Store Connect 의 일회용 코드 파일을 넣으면 나머지는 그 기기에 예비로 둔다.
- 묶음은 공개 DB 라 앱을 뜯는 사람은 읽을 수 있다. 작게 두는 까닭이다. 기록 이름은 `LeeoOfferCodePool.swift` 머리말.

### 선물 기간: 평생 · 1개월 · 1년 (v3.79)

`LeeoGiftConfig(term:)` 으로 받는 사람이 얻는 기간을 정한다. 구독 선물 가격은 같은 기간 구독의 약 80% 로 둔다(선물하면 20% 싸게).

| term | 받는 상품(`grantsProductID`) | 오퍼 코드 | 묶음 열쇠 |
|---|---|---|---|
| `.lifetime`(기본) | 평생(비소모성) 상품 | 그 상품의 무료 오퍼 코드 "LeeoKit Gift" | 번들 ID |
| `.month` | 월 구독 | 월 구독의 1개월 무료 "LeeoKit Reward 1M" | `<번들>#<월 구독 ID>` (채택 보상 묶음과 같다) |
| `.year` | 연 구독 | 연 구독의 1년 무료 "LeeoKit Gift 1Y" | `<번들>#<연 구독 ID>` |

- 구독 선물은 무료 기간이 끝나면 받은 사람의 구독이 이어진다(해지하지 않으면 요금이 나간다). 결제 화면 · 보내는 글이 그것을 알린다.
- 등급 · 기간마다 선물은 `moreGifts` 에 하나씩 더한다(구독 상품 하나에 선물 하나). 선물 상품 ID 와 묶음 열쇠는 서로 달라야 한다.
  선물 화면(`LeeoGiftPickerView`)은 적은 순서대로 "Plus 1개월" · "Plus 1년" · "Pro 1개월" · "Pro 1년" 처럼 등급 + 기간과 값을 한 줄씩 보이고, 처음에는 마지막 줄을 고른다.
- 할인 표시 (v3.82): 구독 선물 줄은 받는 구독(`grantsProductID`)의 값을 함께 불러와 정가를 긋고 `-20%` 배지를 붙인다. 할인율은 두 실제 값으로 셈한다(`round((1 - 선물/정가) × 100)`, 5% 미만이면 안 보인다). 정가를 못 불러오면 선물 값만. VoiceOver 는 "정가 X, 선물 가격 Y, 20% 할인". 계약에서 고칠 것은 없다. 평생 선물은 그대로. 구독 선물이 하나뿐인 화면(`LeeoGiftView`)도 같은 줄 하나로 기간 · 값 · 할인을 보인다(v3.82.1).

```swift
let hub = "iCloud.com.Ysoup.FeedbackHub"
LeeoPurchaseConfig(
    productIDs: ["app.plus.monthly", "app.plus.yearly", "app.pro.monthly", "app.pro.yearly", "app.pro.lifetime"],
    gift: LeeoGiftConfig(productID: "app.gift.pro", grantsProductID: "app.pro.lifetime",
                         containerIdentifier: hub, sellsGifts: true),                       // Pro 평생 (있으면)
    moreGifts: [
        LeeoGiftConfig(productID: "app.gift.plus.1m", grantsProductID: "app.plus.monthly",
                       containerIdentifier: hub, sellsGifts: true, tierName: "Plus", term: .month),
        LeeoGiftConfig(productID: "app.gift.plus.1y", grantsProductID: "app.plus.yearly",
                       containerIdentifier: hub, sellsGifts: true, tierName: "Plus", term: .year),
        LeeoGiftConfig(productID: "app.gift.pro.1m", grantsProductID: "app.pro.monthly",
                       containerIdentifier: hub, sellsGifts: true, tierName: "Pro", term: .month),
        LeeoGiftConfig(productID: "app.gift.pro.1y", grantsProductID: "app.pro.yearly",
                       containerIdentifier: hub, sellsGifts: true, tierName: "Pro", term: .year),
    ])
```
  `poolKey` 는 비워 둔다 — 구독 선물은 저절로 `<번들>#<구독 상품 ID>` 이고, 허브가 같은 열쇠로 채운다.
- Preflight `gift.termMismatch`: 상품 ID 의 기간 낱말(monthly · yearly · annual · lifetime)이 `term` 과 어긋나면 오류. 기간 낱말이 없는 ID 는 보지 않는다.
- 이미 그 구독을 쓰는 사람이 구독 선물 코드를 받을 수 있는지는 오퍼 코드의 자격(새 · 만료 · 기존 구독자)을 따른다. 허브는 기존 구독자까지 먼저 시도하고, Apple 이 거절하면 새 · 만료만으로 만든다.

## 의견 답장 (v3.15)

회신 이메일은 대개 비어 온다. 그래도 개발자가 되물을 수 있게, 보낸 의견에 답장을 단다.

- 보내면 recordName 이 이 기기 장부에 남는다(`LeeoFeedbackService.sentFeedback`).
- 개발자는 인박스에서 밀어서 답장하거나 `sendReply(toFeedback:message:)` 를 부른다.
  답장 레코드 이름은 `reply-<피드백 recordName>` 이라 앱이 ID 로 바로 읽는다(쿼리·인덱스 없음).
- 사용자는 설정의 `LeeoSentFeedbackRow<Spec>()` (안 읽은 답장 배지) → `LeeoFeedbackRepliesView` 에서 읽는다.
  `LeeoSupportSection` 에는 이미 들어 있다.
- 화면 맨 위 숫자 셋(보낸 의견 · 채택됨 · 개발자 답장)은 누르면 그것만 보인다. 그 아래는 채택이 Plus · Pro 까지
  몇 개 찼는지 도장으로 보인다. 아직 채택이 없는 사람에게도 목표를 보여 주되, **이 앱이 파는 월 구독에 있는 등급만**
  (`LeeoFeedbackRewards.expectedItems`, 상품 ID 에 `plus` · `pro` 와 `month` 가 있어야 한다). 월 구독이 없는 앱에는 나오지 않는다.
- Xcode 에서 바로 깐 Debug 빌드의 의견은 CloudKit **Development** 로 간다. 피드백 허브(Production)에는 안 보인다.
  TestFlight · App Store 빌드만 Production 이다.
- **읽음 확인.** 사용자가 답장을 열어 보면 앱이 같은 타입으로 `read-<피드백 recordName>` 레코드를 만들고
  `message` 에 읽은 답장 글을 그대로 적는다(답장 레코드는 개발자 것이라 거기에는 쓸 수 없다).
  개발자(피드백 허브)는 두 글이 같으면 읽은 것으로 본다. 답장을 고치면 다시 안 읽음이고, 앱은 확인을 한 번 더 보낸다.
  못 보냈으면(오프라인 · iCloud 꺼짐) 장부에 남아 다음 답장 확인 때 다시 보낸다.

Dashboard 에서 앱(컨테이너)마다 한 번:

1. 레코드 타입 `FeedbackReply` (필드 `feedbackID` · `message` · `appId`, 모두 String)
2. Security Roles 의 World 에 Read (Authenticated 의 Create 는 기본 그대로 — 읽음 확인이 이것으로 들어간다)
3. Production 배포

배포 전에는 답장 읽기가 조용히 빈 결과다. 의견 보내기는 영향이 없다.

### 답장이 왔다고 알리기

설정에 들어가지 않는 사람도 답장을 알게, 두 가지를 단다.

```swift
@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .leeoFeedbackReplyNotice(MyAppSpec.self)   // 1. 앱 안 시트
        }
        .leeoFeedbackReplyRefresh(MyAppSpec.self)           // 2. 백그라운드 → 로컬 알림 (iOS)
    }
}
```

1. 앱 안 시트: 앱이 앞으로 올 때마다 설정의 배지와 같은 기준(안 읽은 답장)으로 보고, 있으면 보낸 의견 화면을 시트로 띄운다. 로컬 알림을 이미 받았어도 안 읽었으면 뜬다. 시트에서 읽음으로 적혀 되풀이되지 않는다. 서버는 10분에 한 번까지만 읽는다. 알림 권한이 필요 없다. 보낸 의견이 없는 기기는 서버를 읽지 않는다.
2. 로컬 알림: 앱이 뒤로 갈 때 백그라운드 새로고침을 예약(4시간 뒤 이후, 실제 시각은 iOS 가 정함)하고, 깨면 새 답장을 알림으로 보낸다. **이미 알림을 허락한 앱에서만** 보낸다. 답장 때문에 권한을 묻지 않는다. Info.plist 에:
   - `BGTaskSchedulerPermittedIdentifiers` 에 `com.leeokit.feedback.replies`
   - `UIBackgroundModes` 에 `fetch`

   빠뜨리면 예약만 실패하고 1번은 그대로 동작한다.

로컬 알림은 같은 답장으로 두 번 보내지 않는다(시트로 이미 봤으면 보내지 않음). 개발자가 답장을 고치면 한 번 더.

함께 바뀐 것:

- `LeeoFeedbackView(extraInfo:)`: 자동 첨부 정보에 앱이 줄을 덧붙인다(보낸 곳, 상태). 기존 `deviceInfo` 필드에 담으므로 스키마를 건드리지 않는다.
- 자동 첨부 첫 줄이 `App 5.1.7 (21) | iPhone17,2 | iOS 26.1` (빌드 번호 · 기종 식별자).
- 기능 제안도 사진을 받고, 세 번째 선택 질문 "지금은 어떻게 하고 계세요?" 가 붙는다.
- 사진과 함께 저장이 실패하면 사진만 빼고 한 번 더 보낸다. 사진 필드가 배포되지 않아도 글은 간다.

## 아이폰 듀오 (Fold, v3.21)

접히는 아이폰(바깥 466×678pt, 안쪽 669×951pt)에서 **접힌 선을 사이에 두고 고르는 쪽과 결과 쪽**을 세운다.
클립키보드에서 처음 만들고 여러 앱이 같이 쓰도록 옮겼다.
접히는 기기는 아이폰뿐이지만 API 는 모든 플랫폼에서 컴파일된다(v3.43) — macOS · visionOS · watchOS 에서는 늘 접힌 상태로, `FoldSplitView` 는 고르는 쪽만 그린다. 앱 코드에 `#if os(iOS)` 를 달지 않아도 된다.

```swift
// 앱 루트에 한 번. 시트 · 알림창이 접힌 선을 비키는 장치도 여기서 켜진다.
ContentView().foldAware()

// 화면: 가로로 펴면 왼쪽 | 오른쪽, 세로로 펴면 아래 | 위. 접혀 있으면 고르는 쪽만.
FoldSplitView { 목록 } result: { 고른_것 }

// 탭: 펴면 시스템 탭바 대신 고르는 쪽 판 바닥에 막대가 선다.
TabView { ….foldTabBarRoom() }.foldTabBar(items: …, selected: tab) { tab = $0 }
```

- 펼쳤는지는 `@Environment(\.foldLayout)` 로 읽는다. 판 한 장 크기는 `choosePaneSize`.
- 시트는 세로면 아래 판 높이까지만, 가로면 오른쪽 판에 선다. 알림창은 고르는 쪽 판 가운데에 선다.
- 개발용 실행 인자: `-FoldPretend`(폰 시뮬레이터 창을 펼친 화면으로), `-FoldPreview`(아이패드에서 안쪽 화면 틀).
- ⚠️ Xcode 27.0 으로 빌드하면 듀오에서 호환 틀(아이폰 크기)로 뜬다. 듀오 배치는 27.1 빌드부터 켜진다.

## 손쉬운 사용 (v3.26)

LeeoKit 화면(페이월 · 세 칸 요금제 · 피드백 · 로드맵 · 선물 · 팁 · 함께 쓰는 앱 · 듀오 탭 막대)은
VoiceOver · 음성 명령 · 다이내믹 타입 · 다크 모드 · 색 없이 구별 · 동작 줄이기에서 그대로 쓸 수 있다.
앱이 따로 할 일은 없다 — 앱 쪽 화면만 맞추면 손쉬운 사용 선언을 할 수 있다.

- 제목은 머리말(`.isHeader`), 고른 칸은 `.isSelected`, 꾸밈 아이콘은 숨긴다. 결제 중 스피너가 선 단추도 이름을 읽는다.
- 화면 글과 읽는 이름이 다른 단추(가격이 붙은 칸 · "보내기")는 `accessibilityInputLabels` 로 보이는 말로도 누른다.
- 선물 코드 여덟 칸: 실제 입력칸이 칸들 뒤에 같은 폭으로 깔려 있어 VoiceOver 로 만져 찾고 "선물 코드 탭" 으로 누른다.
  값은 한 글자씩 읽는다(`speechSpellsOutCharacters`).
- 아주 큰 글자(접근성 크기)에서는 가격 · 단추가 옆이 아니라 아래로 내려선다.
- ⚠️ `LeeoStyle.textFaint` 는 **꾸밈 전용**이다. 읽어야 하는 글은 `textMuted` 로 — 앱 테마를 넣을 때도
  `text` · `textMuted` 는 바탕과 4.5:1 이상, `accent` 는 흰 글자와 4.5:1 이상인 색을 준다(단추 글자가 흰색이다).

## 축하 · 감사 (LeeoCelebration, v3.58) — 돈을 낸 순간에만 한 번

루트 화면(온보딩이 끝난 뒤 보이는 화면)에 한 줄:

    ContentView().leeoCelebrations(appName: MyAppSpec.displayName)

- 앱을 쓰는 중에 유료가 되거나 등급이 오르면(구매 · 선물 코드 · 가족 공유) → 콘페티 + "축하합니다! 이제 Pro입니다"
- 팁(도네이션)을 보내면 → 콘페티 + "감사합니다! 보내 주신 응원으로 계속 다듬을게요."
- 무료 사용자, 이미 유료인 사람(업데이트 뒤 · 새 기기 · 복원)에게는 띄우지 않는다.
- 콘페티(v3.71)는 카드 위로 두세 번 시차를 두고 **팡팡 터진다**. 띄울 때마다 색 묶음(소르베 · 캔디 · 라벤더 · 샴페인 · 앱 색),
  터지는 자리 · 방향 · 세기 · 도는 속도, 모양 섞임(둥근 조각 · 동그라미 · 하트 · 별 · 반짝이 · 리본 · 꼬불 띠)이 무작위다.
  머리 그림은 기호 대신 손으로 그린 듯한 하트(감사) · 별(축하) — 부드러운 빛 · 동그란 바탕 · 윤기 · 작은 반짝이(`LeeoDrawnMark`).

판정은 `LeeoStore` 가 권한을 읽을 때마다 알아서 한다 — 결제 화면마다 붙일 것이 없다. 등급 이름은 `LeeoTier.name`,
등급이 없는 앱은 "Pro". 개발 · 맥 강제 해제(`unlockOverride`)는 축하하지 않는다.
자체 스토어를 쓰는 앱은 권한을 다시 읽은 뒤 `LeeoCelebration.shared.noteOwned(tierID:tierName:justNow:)` 를 부른다. 동작 줄이기를 켠 사람에게는 콘페티가 날지 않고 제자리에서 반짝이다 사라진다.

## Siri와 단축어 (LeeoShortcuts, v3.45) — 모든 앱 필수

모든 LeeoKit 앱은 Siri · 단축어 앱에 나올 **App Shortcuts** 를 갖는다(`AppShortcutsProvider` 하나).
그러면 설정의 `LeeoSupportSection` 에 "Siri와 단축어" 행이 저절로 생긴다 — 단축어 이름 · Siri 에게 할 말을
그 언어로 보여 주고, 애플 표준 단추(`ShortcutsLink`)로 단축어 앱의 이 앱 칸을 연다. 목록은 빌드가 앱에 묶는
`Metadata.appintents` 에서 읽으므로 앱이 다시 적을 것이 없다.

`LeeoPreflight` 가 앱 안에서 두 가지를 **오류**로 잡는다(`specIsReleasable` 시험이 배포를 막는다):
- `shortcuts.missing` — App Shortcuts 가 없다.
- `shortcuts.untranslated` — 단축어 이름(`shortTitle`)의 번역이 앱에 묶이지 않았다. 단축어 앱에 키(보통 영어)가 그대로 나온다.
  가장 흔한 원인: `Localizable.xcstrings` 가 위젯 타겟에만 들어 있고 앱 타겟에는 빠졌다.

Siri 로 할 수 있는 일의 빈틈은 **경고**로만 알린다(배포를 막지 않는다). 같은 `Metadata.appintents` 를 읽는다:
- `intents.openOnly` — 단축어가 모두 앱을 열기만 한다(`openAppWhenRun` 또는 `OpenIntent`). 앱 밖에서 끝나는 일이 없다.
- `intents.noParameterPhrase` — 단축어 문장에 `${applicationName}` 말고 고를 칸(`${매개변수}`)이 하나도 없다.
- `intents.noReturnValue` — 값을 돌려주는(`ReturnsValue`) 인텐트가 없어 단축어 앱에서 결과를 이어 쓸 수 없다.

Siri 에게 할 말은 `AppShortcuts.xcstrings`(앱 타겟), 단축어 · 인텐트 이름과 Siri 의 대답은 `Localizable.xcstrings`(앱 타겟)에
앱의 모든 언어로 둔다.

## 백업 금고 (LeeoVault, v3.30)

사용자의 기록이 날아가지 않게 하는 세 겹. **`LeeoKit.bootstrap` 을 앱 시작에서 가장 먼저 부르면 켜진다**
(bootstrap 을 안 쓰는 앱은 `LeeoVault.start(MySpec.self)`). 설정의 `LeeoSupportSection` 에 "백업 및 복원" 행이 저절로 생긴다.

1. **이 기기** — 매일 한 번, 그리고 **업데이트 직후 첫 실행에서 저장소를 열기 전에** Documents · Application Support ·
   앱 그룹 · UserDefaults 를 통째로 떠 둔다(`Library/LeeoVault`). APFS 복제라 즉시 끝나고 바뀐 만큼만 자리를 쓴다.
   구조 이전이 어긋나도 "업데이트 직전" 으로 되돌린다. 기기 백업에서는 뺀다(원본은 이미 백업된다).
   샌드박스 없는 맥 앱(v3.84.1)은 Documents · Application Support 가 사용자 전체 폴더라 `Application Support/<번들ID>` 만 뜨고,
   금고도 `Library/LeeoVault/<번들ID>` 에 따로 둔다. 도중에 실패한 반쪽짜리는 남기지 않는다.
2. **iCloud** — 하루 한 번 최신 한 벌을 묶어(Apple Archive) 사용자 iCloud 의 **private DB** 에 올린다.
   폰을 바꾸거나 앱을 지워도 되살린다. 개발자는 볼 수 없다. 정해진 이름의 칸을 돌려 써서 조회·인덱스가 필요 없다.
   **한 설치는 자기가 올린 백업만 덮는다**(v3.92.3) — 새로 깐 기기의 빈 백업이 옛 폰의 백업을 밀어내지 않는다.
   옛 폰 · 다른 기기의 백업은 사용자가 "백업 및 복원" 화면에서 밀어 지울 때만 사라진다.
3. **파일** — `.leeobackup` 으로 내보내고 가져온다.

복원은 예약만 하고 **다음 실행 맨 처음**(저장소가 열리기 전)에 한다. 그 직전 상태를 `beforeRestore` 로 떠 두므로
복원도 되돌릴 수 있고, 도중에 실패하면 직전 상태로 돌려놓는다.

```swift
enum MySpec: LeeoAppSpec {
    static let appGroups = ["group.com.example.app"]   // 위젯과 나눠 쓰는 기록이 있으면 반드시
    // static let vaultUsesICloud = false               // 피드백 허브 컨테이너가 entitlements 에 없으면
}
```

- ⚠️ iCloud 쪽은 피드백 허브 컨테이너에 레코드 타입 `LeeoBackup` 이 **Production 에 배포돼 있어야** 한다 →
  [docs/VAULT.md](docs/VAULT.md). 없으면 올리기만 실패하고(화면에 이유가 뜬다) 이 기기 · 파일 백업은 그대로 돈다.
- 200MB 를 넘는 묶음은 iCloud 에 올리지 않고 "파일로 내보내 보관" 을 권한다.

## 공휴일 (LeeoHolidays, v3.98) — 43개 나라, 캘린더 권한 없이

골드위크의 공휴일 표를 옮겨 왔다. **공휴일이 필요한 앱은 모두 이것을 쓴다** — 앱마다 표를 두면 한쪽만 고쳐진다.
`import LeeoKit` 에는 딸려 오지 않는다. 쓰는 타겟에 `LeeoHolidays` 제품을 따로 연결한다.

```swift
import LeeoHolidays

PublicHolidays.name(on: day)                    // "크리스마스" 같은 이름. 기기 지역의 나라 · 앱 언어. 아니면 nil
PublicHolidays.all(in: 2027, country: .korea)   // 한 해 전부. 지역은 region: "DE-BY"
PublicHolidays.isReliable(2031, country: .korea) // 그해 날짜가 확정인가 (어림이면 false)
```

- 대체공휴일 · 정해진 선거일은 든다. **임시공휴일은 정해지면 `HolidayTables` 를 고치고 버전을 올린다.**
- 해마다 고칠 표: 한국 음력 · 선거일(2030년까지), 중국 · 러시아(2027년까지), 인도네시아 · 싱가포르 정부 발표, 스페인 자치주.

## 다국어

원문은 한국어(카탈로그 `sourceLanguage = ko`)이고 22개 언어 번역을 담는다
(en · de · es · fr · it · pt-BR · ja · zh-Hans · zh-Hant · ru · id · th · vi · cs · da · el · fi · nb · nl · pl · sv · tr).

- **기본 언어는 en이다** (`defaultLocalization`, v3.10). 기기 언어가 패키지에 없는 언어면
  (독일어 등) 영어로 떨어진다. 전에는 ko여서 외국 사용자에게 한국어가 떴다.
- ⚠️ 그래서 카탈로그에 **ko 값을 명시**해 둬야 한다. 원문 언어라도 값이 없으면 ko.lproj가
  안 생기고, 그러면 한국어 사용자가 영어를 본다. 문자열을 넣은 뒤 한 번 돌린다:
  `python3 scripts/fill-source-ko.py` — 빠뜨리면 `LocalizationFallbackTests`가 잡는다.
- ⚠️ 번역이 빠진 줄은 그 언어의 사용자에게 **한국어 키 그대로** 보인다 (iOS 는 다른 언어로 대신하지 않는다).
  문자열·언어를 넣은 뒤 `python3 scripts/check-l10n.py` — 언어별 빈칸 · ko 외 한글 · 포맷 지정자 불일치를 세고, 0 이 아니면 실패한다.
- 앱 이름(교차 홍보 카드)은 그 언어의 **스토어 이름**을 쓴다. 한국어 이름을 다른 언어 값에 남기지 않는다.
- 숫자가 붙는 줄(`%d일` 등)은 cs·pl 처럼 꼴이 여럿인 언어에서 복수형(variations)으로 넣는다.
- 앱도 같은 모양이면 같은 세 가지(개발 지역 en · `CFBundleLocalizations` · 카탈로그 ko 값)가 필요하다.

## 4.0 마이그레이션

깨지는 변경은 없다. 3.x 에서 쓰던 코드는 그대로 빌드된다. 버전만 올리면 달라지는 것은 요금제 화면(`LeeoPaywallView`)의
줄 순서와 문구 — 월 → 연 → 평생, 연간이 먼저 골라져 있다. 새로 쓸 수 있는 것은 설정 뼈대(`LeeoSettingsList`)와
상태 표시(`LeeoStatus`).

## 3.0 마이그레이션

계약에 `legal`·`monetization`이 **필수**로 추가됐다. 기존 앱은 두 줄만 넣으면 된다.

```swift
// 추가
static let legal = LeeoLegalConfig(privacyURL: ..., supportURL: ...)
static let monetization = LeeoMonetization.free   // 또는 .paidUpfront / .freemium(...) ...

// 삭제 — monetization 에서 자동으로 유도된다
- static let paywall = LeeoPaywallConfig(productIDs: [...], termsURL: ..., privacyURL: ...)

// 앱 시작 지점에 추가 (권장)
init() { LeeoKit.bootstrap(MyAppSpec.self) }
```

`paywall`을 지우지 않고 남겨두면 그 값이 계속 우선하지만, `monetization`과 어긋나면
프리플라이트가 `paywall.contradiction` 오류로 잡는다.

운영 정책 §4에 따라 **한 번에 전 앱을 올리지 않는다.** 각 앱은 자기 버전에 핀 고정해 두고,
그 앱을 만질 일이 생겼을 때 위 두 줄을 넣으면서 올린다.

## 개발

```bash
swift build
swift test
```

## 플랫폼

iOS 17+ · macOS 14+ · Mac Catalyst 17+

**visionOS 창 바탕은 칠하지 않는다.** 화면 바탕은 `.leeoPageBackground(Color.paper)` 로 — Vision Pro 에서는 아무것도 하지 않는다.
`.background(Color…)` 를 창 맨 바깥에 바로 쓰면 유리 창이 불투명한 검은 판이 된다.

## 요금제 링크 (LeeoPaywallLink, v3.47) — App Store 이벤트에서 바로 요금제로

App Store '앱 내 이벤트'(세일 카드)는 앱 안으로 들어가는 링크가 있어야 심사에 낼 수 있다.
링크는 `<번들 ID 소문자>://paywall` 하나로 정했다.

1. 앱 타겟 Info.plist 의 `CFBundleURLTypes` 에 번들 ID 소문자 스킴을 더한다.
2. 루트 화면에 한 줄: `.leeoPaywallLink { PaywallView() }` — 그 앱의 요금제 화면을 넘긴다.

이벤트에 적을 주소는 `LeeoPaywallLink.url`.

## 할인 전면 배너 (LeeoSale, v3.49) — 할인 기간에 앱을 열면 한 번

`.leeoPaywallLink` 를 붙인 앱은 따로 할 일이 없다. 할인 기간이면 앱을 연 뒤 전면 배너를 띄우고,
단추를 누르면 그 줄이 여는 요금제 화면이 열린다.

- 언제 · 어느 앱: 레포 맨 위 `sale.json`. 앱은 반나절에 한 번 받아 온다 — **다음 할인은 이 파일만 고치면 된다**(앱 업데이트 없이).
  `announce` 부터 "곧 시작해요", `start` ~ `end` 는 "지금 할인 중". `apps` 에 번들 ID 가 있는 앱에만 뜬다.
  파일을 고치면 `LeeoSale.builtIn` 도 같게 고친다(테스트가 둘을 맞춰 본다).
- 할인 값: App Store Connect 의 **첫 구독 오퍼**. 할인 중에는 StoreKit 에서 실제 값을 읽어 "최대 N%" 와 원래 값 / 할인 값을 보여 준다.
- 누구에게: 이미 유료(구매 · 선물 · 그랜드파더링)거나 첫 구독 할인을 받을 수 없는 사람에게는 띄우지 않는다. 처음 깐 날도 쉰다.
- 얼마나 자주: 하루에 한 번. [3일 동안 보지 않기] 를 누르면 사흘 쉰다.
- LeeoStore 를 쓰지 않는 앱만 상품 ID 를 알려 준다: `LeeoSale.productIDs = StoreKitManager.allIds`
- `.leeoPaywallLink` 없이 링크를 직접 받는 앱은 루트에 `.leeoSaleBanner { 요금제 열기 }` 한 줄.
- UI 시험 · 스크린샷은 앱을 `-LeeoSaleOff YES` 로 띄운다(v3.63.1) — 배너가 화면을 덮어 단추를 가리고 그림에 찍힌다.

## 새 버전 안내 (LeeoUpdate, v3.50) — 무엇이 좋아졌는지 한 번, 강제하지 않고 (새 기능 알림)

`.leeoCelebrations` 를 붙인 앱은 할 일이 없다. App Store 에 깔린 것보다 새 버전이 있으면
가운데 카드(`LeeoPromptCard`)로 "새 버전이 나왔어요 · 버전 X에서 좋아진 점" 과 릴리즈 노트 앞 세 줄, [업데이트] 를 보여 준다.

- **업데이트한 뒤 처음 열었을 때도** 같은 카드로 "업데이트했어요 · 버전 X에서 좋아진 점" 을 한 번(v3.69).
  자동 업데이트로 올라간 사람은 앞의 카드를 볼 틈이 없어 무엇이 바뀌었는지 모른다. [업데이트] 단추는 없고,
  스토어 글이 깔린 버전의 것이고 글이 있을 때만 뜬다. 업데이트 전에 이미 본 버전이면 다시 띄우지 않는다.
- 버전마다 딱 한 번. 손대지 않으면 12초 뒤 저절로 걷히고, 화면을 막지 않는다.
- 이 기기 OS 로 받을 수 없는 버전이거나 처음 깐 날이면 띄우지 않는다.
- 글은 iTunes 조회(`lookup?bundleId=`)의 `releaseNotes` — 배포 때 `RELEASE_NOTES.md` 에서 올라간 그 글이다.
- 다른 자리에 붙이려면 `.leeoUpdateBanner()`.

## 개발자 공지 (LeeoNotice, v3.70) — 허브에서 쓰면 모든 앱에, 한 번

`LeeoKit.bootstrap` 과 `.leeoCelebrations` 를 쓰는 앱은 할 일이 없다. LeeoKit 만 올리면 피드백 허브 ▸ 운영 ▸ 공지에서
쓴 글이 화면 가운데 조용한 카드로 한 번 뜬다(제목 · 본문 · 링크가 있으면 [자세히 보기]).

- 대상은 **모든 앱** 또는 **앱 하나**. 기간(시작 · 끝) 안에서만 보이고, 허브에서 [지금 끝내기] 로 바로 내린다.
- 공지마다 기기마다 딱 한 번 — 띄운 순간 본 것으로 적는다. 여럿이면 가장 늦게 시작한 것부터, 한 번에 하나.
- 처음 깐 실행(온보딩)에는 띄우지 않고, 축하 · 답장 · 새 버전 카드와 겹치지 않는다(`LeeoPromptStage`).
- 실행을 막지 않는다. 화면이 뜬 뒤(그리고 앱이 앞으로 올 때) 한 시간에 한 번까지 읽고, 실패하면 남겨 둔 것을 쓴다.
- 글은 기본 한 벌에 언어별 번역을 더할 수 있다(`translations`). 기기 언어 → 영어 → 기본 글 순서로 고른다.
- 기록: 피드백과 같은 공개 DB, 레코드 타입 `Notices`, 이름 `notices-all` · `notices-<appIdentifier>`,
  필드 `items`(String, 공지 배열 JSON). 이름으로 읽으므로 인덱스가 필요 없다.
  ⚠️ 이 타입이 Production 에 배포되기 전에는 아무것도 뜨지 않는다(앱은 깨지지 않는다).

## 응원 부탁 (LeeoSupportAsk, v3.71) — 모든 앱이, 드물게, 도움이 된 순간에

`LeeoKit.bootstrap` 과 `.leeoCelebrations` 를 쓰는 앱은 할 일이 없다. 잘 쓰는 사람이 **무언가를 막 해낸 순간**
(`registerSignificantEvent`)에 가운데 카드로 한 번 묻는다:

> 함께한 지 42일째예요
> 혼자서 더 나은 하루를 바라며 이 앱을 만들고, 이 일로 생계를 꾸려요. 구입과 팁이 다음 업데이트를 만듭니다.

- **언제**: 실행 5번 · 설치 7일 · 해낸 일 10번이 지난 뒤. 이번 실행에 공지 · 축하 · 리뷰 · 질문 · 앱 추천 · 페이월이 하나라도
  떴으면 묻지 않고(`LeeoPromptStage.anythingThisLaunch`), 하루 안에 리뷰를 물었어도 묻지 않는다.
- **얼마나 드물게**: `LeeoTipAskPolicy` 그대로 — 물으면 60일, 팁을 낸 사람은 180일, '다음에' 세 번 · '앞으로 이 메시지 보지 않기' 면 끝.
  앱이 직접 띄우는 `.leeoTipAsk` · `LeeoTipAskCard` 와 **같은 기록**(팁 엔진의 열쇠)을 써서 두 번 묻지 않는다.
- **무엇을**: 유료 등급을 아직 다 갖지 않았고 `.leeoPaywallLink` 가 붙어 있으면 [요금제 보기]. 이미 다 가졌거나
  요금제 화면을 열 수 없고 팁을 팔면 팁 세 개(카드 안에서 바로 결제). 둘 다 아니면 묻지 않는다.
  ⇒ `.leeoPaywallLink` 가 없는 유료 앱은 팁만 묻는다. 요금제도 권하려면 그 한 줄을 단다.
- 해낸 일을 세지 않는 앱(`registerSignificantEvent` 를 안 부르는 앱)에는 뜨지 않는다 — 도움이 됐다는 신호가 없다.
- 같은 한 줄이 페이월(구매 단추 아래) · 팁 화면 · 부탁 카드에 선다(`LeeoSupportWords.why`). 분석 이벤트 `support_ask_shown`(kind: tip · purchase).

## 인터뷰 설문 (LeeoInterview, v3.73) — 오래 쓴 사람에게 한 번, 짧게 묻고 인터뷰를 청한다

루트 화면에 `.leeoInterviewSurvey(Spec.self)` 한 줄. 처음 쓴 지 7일이 지났고 핵심 행동(`.coreAction`)을 3번 이상 한 사람에게
(핵심 행동을 보내지 않는 앱이면 5번 이상 켠 사람) **핵심 행동 직후 한 번** 시트로 묻는다 — 어떻게 알게 됐는지(고르기) ·
어떤 일에 쓰는지(한 줄) · "15분 이야기 나눠 주실 수 있나요?" 에 좋다면 연락처(이메일 · 메신저 ID). 판단은 기기 안에서만,
설치마다 한 번이라 닫아도 · 버전이 바뀌어도 다시 묻지 않는다. 핵심 행동은 `LeeoAnalyticsCenter` 를 거치면 기기 안에서도
센다(`LeeoEngagement.coreActionCount`). 답은 피드백 허브로 — `type` 이 연락처가 있으면 `interview`, 없으면 `survey`, 연락처는
원래 있던 `contactEmail` 칸, `deviceInfo` 에 `알게 된 곳:` · `설치:` · `핵심 행동:` 줄. 새 필드가 없어 스키마 배포가 필요 없다.
끄거나 문구를 바꾸려면 Spec 에 `static var interview: LeeoInterviewConfig { .init(useQuestion: "…") }` (`.off` 로 끔).
확인할 때는 실행 환경변수 `LEEO_INTERVIEW_FORCE=1` — 조건 없이 켤 때 바로 뜬다. 연락처를 받으므로 그 앱의 App Store
개인정보 라벨에 '연락처 정보 — 이메일 주소(개발자 연락용, 사용자와 연결)' 를 더한다.

## 앱이 먼저 꺼내는 카드는 한 가지 꼴 (LeeoPromptCard, v3.74)

공지 · 새 버전 · Siri 소개 · 앱 추천 · 베타 테스터 제안 · 축하 · 응원 부탁이 모두 같은 가운데 카드로 뜬다.
예전에는 Siri 소개 · 새 버전 · 앱 추천이 화면 아래의 작은 카드(footnote · caption 글씨, 12~15초 뒤 저절로 걷힘)였고,
축하 · 공지는 가운데 큰 카드라 크기와 글씨가 제각각이었다.

- 어두운 바탕 + 가운데 카드(최대 폭 380, 안쪽 24). 바깥을 누르거나 버튼으로 닫는다. 저절로 걷히지 않는다.
- 머리 그림 64pt → 머리말(.body 굵게, 강조색) → 제목(.title2 굵게) → 본문(.body) → 그림 줄(.body) → 주 버튼 50pt · 보조 버튼 44pt.
- 한 번에 하나만 — 띄우기 전에 `LeeoPromptStage` 에서 자리를 받는다. 묻는 것(앱 추천 · 응원 부탁 · 베타 제안)은 켤 때 하나까지.
- 카드에서 다른 시트(Siri 모두 보기 · 요금제)로 갈 때는 카드가 걷힌 뒤에 시트를 올린다 — 겹쳐 뜨지 않게.

## 베타 테스터 (LeeoBeta, v3.74) — TestFlight 공개 링크로 앱 안에서 모집

계약에 링크 하나를 적으면 설정의 지원 칸(`LeeoSupportSection`)에 줄이 저절로 선다.

```swift
static let beta: LeeoBetaConfig? = LeeoBetaConfig(
    testFlightURL: URL(string: "https://testflight.apple.com/join/XXXXXXXX")!)
```

- 같은 사람에게 두 번째 실행부터 **한 번** 가운데 카드로 제안한다(`LeeoBetaInviteHost`, `.leeoCelebrations` 가 붙인다). 닫아도 설정 줄은 남는다.
- App Store 빌드: 모집 중이면 누구에게나 설정에 "베타 테스터 되기" 줄이 보인다(v4.9). 먼저 뜨는 제안 카드만 의견을 보낸 적이 있거나 10번 넘게 연 사람에게. 화면은 하는 일 → 받는 것 → 주의 → TestFlight로 참여 순서로, "다음에 할게요" 를 눌러도 줄은 남고 제안 카드만 다시 안 뜬다.
- TestFlight 빌드(`AppTransaction.environment == .sandbox`): 모집 대신 "베타 테스터" 줄과 배지, 이번 과제가 어디 있고 어떻게 알리는지.
- 제안 카드 (v3.83): 웹 페이지를 띄우지 않는 앱 카드다. 받는 사람에 따라 첫 문장이 다르다. 의견이 채택된 사람은 "보내 주신 의견이 앱을 바꿨어요", 의견을 보낸 사람은 "의견 보내 주셔서 고마워요", 자주 연 사람은 "자주 써 주셔서 고마워요"(`LeeoBeta.audience`). 그 아래 혼자 만드는 개발자의 부탁 한 줄, 가벼운 할 일 · 받는 것, "이야기 읽어 보기"(이야기 페이지를 앱 안 Safari 로, 앱의 언어로 `?lang=`), "같이 만들기"(TestFlight) · "다음에 할게요".
- 이야기 페이지는 필요할 때만 — 카드 · 설정 화면의 "이야기 읽어 보기" · "운영 규칙 보기" 가 앱을 떠나지 않고 시트로 연다(`leeoSafariSheet`, macOS 는 브라우저). 닫으면 카드가 그대로 있다.
- 모집 멈추기 (심사 없이): 앱 `RemoteFlags` 레코드(`flags_<appId>`)에 Int64 `betaRecruiting` = 0. 카드와 설정의 모집 줄이 사라진다. 필드가 없으면 모집 중. 테스터 수 상한은 TestFlight 공개 링크의 "테스터 수 제한" 으로도 건다.
- 앱마다 테스트 거리 (v3.84): `LeeoBetaConfig(testFlightURL:, everyday: [...], focus: LeeoBetaFocus(version:, items: [...]))`.
  `everyday` 는 버전과 상관없이 늘 써 보면 좋은 핵심 흐름, `focus` 는 이번 업데이트에서 특히 볼 것으로 **적은 버전의 빌드에서만** 보인다(버전이 다르면 TestFlight 의 "테스트할 내용" 을 가리킨다).
  테스터 화면 차례: 이번 업데이트에서 특히 → 늘 써 보면 좋은 것 → "쓰다가 불편하거나 헷갈렸던 것도 모두 좋은 보고예요" → 보고하는 법. 글은 앱의 String Catalog 로 번역해 넘긴다(`String(localized:)`).
- 테스트 빌드의 인앱 구매는 샌드박스라 유료 기능이 저절로 무료다. 따로 열어 주지 않는다.
- 지원 기록 (v3.89): 제안 카드 · 모집 화면을 보이면 `beta_invite_shown`, 참여 단추를 누르면 `beta_join` 이 사용 통계로 나간다. 허브 '베타 테스터' 칸이 지원한 사람 수로 센다.
- `LeeoKit.bootstrap` 을 쓰지 않는 앱은 시작할 때 `LeeoBeta.start(MyAppSpec.self)` 를 한 번 부른다(v3.89). 없으면 제안 카드가 안 뜨고 지원 기록도 남지 않는다.
- 운영 규칙: https://m1zz.github.io/portfolio-github-pages/beta/ (2주 주기 · 과제 1개 · 두 주기 연속 보고 없으면 쉬는 중 · 6주기면 1개월 이용권). App Store 리뷰 · 별점은 조건에도 보상에도 넣지 않는다.
- 다른 자리에 두려면 `LeeoBetaInviteView(config:)` · `LeeoBetaTesterView(config:)` · `LeeoBetaBadge()` 를 직접 쓴다.

## 큰 글씨 따라가기 (leeoFont, v3.69) — 고정 크기 글자도 설정을 따라

`.font(.system(size: 17))` 는 설정 ▸ 손쉬운 사용 ▸ 더 큰 텍스트를 따라가지 않는다. 디자인이 정한 크기는 지키면서 따라가게:

```swift
Text("오늘").leeoFont(size: 17, weight: .semibold)            // 기본 크기에서는 지금과 같다
Text("12,000원").leeoFont(size: 28, weight: .bold, design: .rounded)
Text("메모").leeoFont(size: 15, relativeTo: .body)             // 커지는 정도를 직접 정할 때
```

- 크기에 가장 가까운 글꼴 스타일(17 → body, 34 → largeTitle …)만큼 함께 커진다(`@ScaledMetric`).
- 장식용 큰 숫자 · 아이콘처럼 커지면 화면이 깨지는 것은 고정 크기로 둔다.
- 숙성도 점검의 "큰 글씨 따라가기" 칸은 앱 코드의 `@ScaledMetric` · `relativeTo:` · `.dynamicTypeSize` 를 본다 — 이 도우미를 쓰면 앱 코드에 `relativeTo:` 가 없어도 동작은 같다.

## 앱 안에서 언어 고르기 (LeeoLanguageLink, v3.52)

기기는 영어인데 이 앱만 한국어로 쓰고 싶은 사람을 위한 설정 한 줄. 앱 언어가 둘 이상일 때만 그린다.

```swift
// 설정의 NavigationStack 안에서 한 줄
LeeoLanguageLink()
```

- iOS 설정 ▸ 앱 ▸ (앱) ▸ 언어 와 같은 값(앱 도메인 `AppleLanguages`)을 쓴다. 두 곳이 늘 같은 것을 본다.
  iOS 설정의 그 칸은 기기에 선호 언어가 둘 이상일 때만 보여서 모르는 사람이 많다.
- 번들 언어는 앱이 뜰 때 정해진다 — 고른 뒤 **앱을 다시 열어야** 바뀐다. 화면이 그 방법을 알려 주고,
  iOS 설정으로 가는 버튼도 둔다(거기서 바꾸면 시스템이 앱을 바로 다시 연다). 앱이 스스로 끄지 않는다.
- 앱 문구 · LeeoKit 문구가 같이 바뀐다. 고를 수 있는 언어는 앱 번들의 언어(`CFBundleLocalizations`)다.
- 문구(`LeeoLanguageText`)는 패키지 카탈로그에 23개 언어로 들어 있다.

**다시 열지 않고 바로 바꾸는 앱** (v4.10) — 문구를 앱이 직접 골라 그리는 앱(한국길찾기)은 LeeoKit 문구가 기기 언어로 남는다.
시작할 때 한 번, 지금 보이는 언어를 알려 주면 LeeoKit 의 모든 문구와 공유 카드가 그 언어로 그려진다.

```swift
LeeoAppLanguage.displayLocale = { MyLanguage.chosen?.locale }   // nil = 번들이 고른 언어. bootstrap 보다 먼저
```

## 내 앱끼리 서로 알리기 (LeeoCrossPromo, v3.56) — 해낸 직후, 2주에 한 번, 한 장

`.leeoCelebrations` 를 붙였고 `LeeoEngagement.shared.registerSignificantEvent()` 를 부르는 앱은 **할 일이 없다.**
사용자가 무언가를 해낸 직후(긍정 행동 기록) 가운데 카드(`LeeoPromptCard`)로 짝지은 앱 **하나**를 보여 준다:
"이 앱과 함께 쓰기 좋은 앱 · <스토어 이름> · 같은 개발자가 만들었어요 · [보기] [×]".

- 언제: 실행 5회 · 설치 3일이 지난 뒤, 마지막으로 띄운 지 14일이 지났을 때(`LeeoCrossPromoPolicy`). 손대지 않으면 15초 뒤 걷힌다.
  축하 카드가 떠 있으면 걷힐 때까지 기다린다.
- 무엇을: 저장소 맨 위 `family-apps.json` 의 그 앱 `pairs` 에서 앞에서부터. 자기 자신 · 이 기기에서 못 받는 앱(아이폰에서 맥 전용 앱) ·
  깔린 앱 · 이미 [보기] 를 눌러 본 앱 · 그 나라 스토어에 없는 앱은 건너뛴다. 아직 안 보여 준 짝이 먼저, 다 보여 줬으면 가장 오래전에 보여 준 짝.
- 앱 이름과 아이콘은 그 나라 App Store 에서 받는다(`lookup?id=`) — 스토어에 올라간 이름 그대로라 현지화할 것이 없다.
- [보기] 는 앱 안 App Store 시트(맥은 App Store 앱)로, 캠페인 값이 붙는다(아래).
- 이벤트: `cross_promo_shown` · `cross_promo_opened` · `cross_promo_closed` (to = 권한 앱 id).
- `registerSignificantEvent()` 를 부르지 않는 앱에는 뜨지 않는다 — 해낸 순간을 모르면 권하지 않는다.

**왜 새 modifier 가 아니라 `.leeoCelebrations` 안인가**: 서른 개 넘는 앱이 이미 루트 화면에 그 한 줄을 달고 있고,
새 버전 카드(`LeeoUpdate`)도 같은 자리에서 뜬다. 같은 자리에 두면 LeeoKit 만 올려도 모든 앱이 받고, 카드끼리 겹치지 않게
한 곳에서 순서를 맞춘다. 따로 붙이는 modifier 를 두지 않은 것도 같은 이유다 — 두 번 달리면 두 번 뜬다.

### 짝 고치기 · 앱 더하기 — `family-apps.json`

앱 업데이트 없이 하루 안에 모든 앱에 퍼진다. 한 줄이 앱 하나다:

```json
{"id": "dalbit", "bundleID": "com.leeo.LullabyRecipe", "appStoreID": "1626715109",
 "platforms": ["iPhone", "iPad"], "scheme": "com.leeo.lullabyrecipe", "pairs": ["burning", "sunflower", "worryparking"]}
```

- 앱은 번들 ID 로 자기를 찾는다. 카탈로그에 없는 앱은 카드를 띄우지 않는다.
- `pairs` 는 그 앱을 쓰는 사람의 **하루에 이어지는** 앱을 셋쯤. 맥 앱의 짝은 맥 앱으로.
- `scheme` 은 깔렸는지 볼 때 쓴다. iOS 는 **보내는 앱** Info.plist `LSApplicationQueriesSchemes` 에 그 스킴이 있어야 답해 준다 —
  없으면 깔린 사람에게도 카드가 뜨고, 시트가 [열기] 를 보여 준다(해는 없다).
- `pass-apps.json` 과 다른 파일이다. 그쪽은 "평생 패스로 열리는 앱" 이라는 약속이라 섞지 않는다.
- 고친 뒤 `swift test --filter LeeoCrossPromoTests` — 짝이 카탈로그 밖을 가리키면 알려 준다.

### 어디서 받았나 — 캠페인 링크 (LeeoStoreCampaign)

LeeoKit 이 **다른 내 앱**의 App Store 페이지를 여는 곳은 모두 캠페인 값을 붙인다:

    https://apps.apple.com/app/id<ID>?pt=<제공자 토큰>&ct=<보낸 앱>-<자리>&mt=8

- 보낸 앱 = 번들 ID 마지막 마디 소문자(`com.leeo.sunflower` → `sunflower`), 자리 = `family`(함께 쓰는 앱 화면) ·
  `handoff`(일 넘기기, 안 깔렸을 때) · `promo`(이 카드) · `pass`(평생 패스 목록). 40자를 넘으면 앱 쪽을 줄인다.
- 앱 안 시트(`SKStoreProductViewController`)에는 같은 값을 `SKStoreProductParameterCampaignToken` · `…ProviderToken` 으로 넘긴다.
- 다른 화면에서 내 앱 페이지를 열 때도 `.leeoStorePage($page)` 에 `LeeoStorePage(appStoreID:surface:)` 를 넣으면 같은 길을 탄다.
- ⚠️ **제공자 토큰은 `family-apps.json` 의 `providerToken` 에 적는다.** App Store Connect ▸ 앱 분석 ▸ 캠페인 ▸
  [캠페인 링크 만들기] 에 나오는 `pt=` 숫자다. 비어 있으면 `ct` 만 붙고, Apple 은 `pt` 없는 링크를 캠페인으로 세지 않는다.
  적으면 LeeoKit 을 올리지 않아도 이미 나간 앱들이 다음 날부터 붙여 보낸다.

**결과 보기**: App Store Connect ▸ 앱 분석 ▸ (받은 쪽 앱) ▸ 획득 ▸ 캠페인. 캠페인 이름(`sunflower-promo` 등)마다
페이지 조회 · 첫 다운로드 · 판매가 나온다. 앞쪽은 보낸 앱, 뒤쪽은 자리다. 사용자가 공유를 허락한 기기만 세고, 하루쯤 늦게 들어온다.
카드가 몇 번 뜨고 눌렸는지는 허브의 `cross_promo_*` 이벤트로 본다.

## 카메라 기법 (LeeoCamera, v4.6) — 열 가지

영화가 카메라로 하는 일을 평소 화면의 크기 · 자리 · 흐림으로 옮긴 도구다. 3D 는 쓰지 않는다. 한 화면에 하나만 쓴다.

| 기법 | 쓰는 순간 | 코드 |
|---|---|---|
| 피사계 심도 | 시트 · 입력창이 뜰 때 뒤 화면이 물러난다 | `.leeoDepth(showSheet)` |
| 초점 이동 | 한 줄을 고르거나 고치는 동안 나머지가 흐려진다 | `.leeoFocus(item.id == picked, active: picked != nil)` |
| 다가가기 | 누른 카드가 그대로 상세 화면이 된다 (iOS 18+) | `.leeoPushInSource(id:in:)` · `.leeoPushIn(id:in:)` |
| 옆으로 돌리기 | 기간 · 종류를 나란히 바꿀 때 | `.leeoPan(selectedIndex)` |
| 스크롤 깊이 | 큰 제목 · 그림이 내용보다 느리게 올라간다 | `.leeoScrollDepth(0.5)` |
| 컷의 호흡 | 화면이 열릴 때 중요한 것부터 들어온다 | `.leeoStagger(0)` `.leeoStagger(1)` … |
| 슬로 모션 | 목표를 채우는 마지막 한 칸만 느리게 | `withAnimation(.leeoSlowFinish) { … }` |
| 화면 밖 암시 | 옆으로 넘기는 카드의 다음 장이 걸쳐 보인다 | `.leeoPeek()` · `.leeoPeekItem()` |
| 물러나기 | 일을 끝내면 목록 전체로 물러나며 맺는다 | `.leeoPullOut(trigger: doneCount)` |
| 조명 변화 | 다 끝내면 화면에 따뜻한 빛이 든다 | `.leeoWarmth(allDone)` |

"움직임 줄이기" 를 켠 사람에게는 크기 · 자리는 움직이지 않고 밝기만 바뀐다.

## 3D 연출 (LeeoStage, v4.5 · v4.8) — 큰 순간 여덟 곳을 영화처럼

**기본은 꺼져 있다.** 앱이 시작할 때 쓸 장면만 골라 켠다. 켜지 않은 장면은 예전 화면 그대로다.

```swift
LeeoStageSwitch.scenes = [.tipThanks, .gradeUp, .betaWelcome]
```

모두 켜려면 `LeeoStageSwitch.isOn = true`.

| 순간 | 어디서 | 장면 |
|---|---|---|
| 유료가 됨 | `.leeoCelebrations` | 빛이 모여 금속 회원 카드가 되고 콘페티가 터진다 |
| 답장 도착 | `.leeoFeedbackReplyNotice` | 봉투가 날아와 봉인이 떨어지고 편지가 펼쳐진 뒤 보낸 의견이 열린다 |
| 의견 보냄 | `LeeoFeedbackView` | 쓴 글이 접혀 봉투에 담기고 봉인이 찍혀 날아간다 |
| 선물 코드 | `LeeoGiftRedeemView` | 상자의 리본이 풀리고 뚜껑이 날아가 카드가 올라온다 |
| 계획이 바뀜 | `LeeoRoadmapView` | 필름이 지나간 뒤 목록이 선다(계획이 바뀔 때마다 한 번) |
| 팁을 보냄 `.tipThanks` | `LeeoTipJarView` · `.leeoCelebrations` | 엔딩 크레딧이 올라가다 마지막 이름 "당신" 에서 멈춘다 |
| 등급이 오름 `.gradeUp` | `.leeoCelebrations` | 요금제를 올려(Plus → Pro) 카드 등급이 오르면 쓰던 카드가 녹아 새 금속으로 굳는다. 처음 유료가 된 것은 `.celebrate` |
| 테스터가 됨 `.betaWelcome` | `.leeoCelebrations` | TestFlight 빌드를 연 사람에게 한 번, 입장권이 날아와 절취선이 뜯긴다(계약에 `beta` 가 있는 앱만) |

- 화면을 누르면 끝 장면으로 건너뛴다. 동작 줄이기를 켠 사람과 손목 · 비전에서는 예전 화면 그대로다.
- 장면은 시각 t 하나로 정해진다(`LeeoStage.draw(t)`) — 시험이 같은 t 로 그려 본다. `LEEO_STAGE_SHOTS=<폴더> swift test --filter LeeoStageTests` 로 그림을 뽑는다.
- 기기에서 다시 보기: 설정의 버전을 일곱 번 눌러 개발자 모드를 켜면 "연출 미리 보기 (개발자)" 줄이 생긴다.

## 손끝의 작은 연출 (LeeoInteraction, v4.5) — 아홉 가지

| 무엇 | 쓰는 법 |
|---|---|
| 좋아요가 사진 위에서 크게 터진다 | `.leeoDoubleTapBurst { like() }` · `.leeoBurst(trigger:)` |
| 사진이 누른 자리에서 펼쳐진다 | `.leeoZoomSource(id:in:isOpen:)` + 루트에 `.leeoZoomOverlay(item:in:)` |
| 창 뒤는 어둡고 흐릿하게 | `LeeoScrim()` · `.leeoDimmedBehind(isPresented)` |
| 틀리면 살짝 흔든다 | `.leeoShake(trigger:)` |
| 숫자가 굴러서 바뀐다 | `.leeoRolling(value)` |
| 불러오는 동안 뼈대 | `.leeoSkeleton(isLoading)` · `LeeoSkeletonRows()` |
| 끌면 늘어났다 돌아온다 | `.leeoRubberBand()` (스크롤 화면은 시스템이 이미 한다) |
| 단추가 기다림을 보여 주고 체크가 된다 | `LeeoAsyncButton("저장") { try await save() }` · `LeeoPhaseIcon` |
| 흐릿했다가 선명하게 | `.leeoBlurIn(isReady)` · `.transition(.leeoBlur)` |

LeeoKit 화면에는 이미 들어가 있다: 카드 뒤 가림막(축하 · 안내 · 응원 부탁), 피드백 보내기 단추, 선물 코드 오류.
동작 줄이기를 켜면 움직임 없이 결과만 보인다. 개발자 모드 ▸ 연출 미리 보기 ▸ 인터랙션 아홉 가지에서 만져 볼 수 있다.

## 진짜 같은 효과 (LeeoEffects, v3.93) — 불 · 비 · 눈 · 빛 · 만지는 것, 스무 가지

그림 파일 없이 셰이더로 그린다. 한 줄씩 붙인다. 모두 움직인다.

| 묶음 | 효과 | 쓰는 법 |
|---|---|---|
| 불과 열 | 불 | `badge.leeoFlames()` · `LeeoFlame()` |
| | 아지랑이 | `card.leeoHeatHaze(from: .bottom)` |
| | 연기 | `LeeoSmoke()` |
| | 타서 사라지기 | `coupon.leeoBurnAway(progress:)` |
| 날씨와 하늘 | 유리에 맺힌 빗방울 | `screen.leeoRainOnGlass(isRaining)` |
| | 눈 · 성에 · 안개 | `.leeoSnow()` · `.leeoFrost()` · `.leeoFog()` |
| | 번개 · 햇살 | `.leeoLightning()` · `.leeoSunbeams()` |
| | 별 · 오로라 | `.leeoStars()` · `.leeoAurora()` |
| 물 | 물결 · 물빛 | `.leeoRipples()` · `.leeoCaustics()` |
| 꾸밈 | 반짝이 · 홀로그램 | `.leeoSparkle()` · `.leeoFoil(tilt:)` |
| | 빛 훑기 | `badge.leeoShine()` |
| 만지는 것 | 김 서림 닦기 | `photo.leeoMistedGlass()` |
| | 은박 긁기 | `prize.leeoScratchOff { reveal() }` |
| | 스티커 떼어 내기 | `sticker.leeoPeel(progress:)` |

세기는 모두 같은 눈금으로 고른다: `.leeoFlames(level: .subtle)`. 은은한 쪽부터 `.subtle` · `.regular`(기본) · `.strong` · `.intense`,
그 사이는 `LeeoEffectLevel(0.4)` 처럼 0...1. 늘 떠 있는 목록에는 `.subtle`, 잠깐 보이는 전면 화면에만 `.intense`.

- **홀로그램은 기기 기울기를 따른다**: 아이폰 · 아이패드에서는 폰을 기울이는 대로 무지개와 글리터가 흐른다(권한을 묻지 않고, 화면에 보이는 동안만 센서를 켠다). 맥 · 비전에서는 저절로 흔들린다. 직접 움직이려면 `leeoFoil(tilt:)` 에 손가락 · 마우스 위치(가로 · 세로 −1...1)를 넣는다.
- **유료 회원 카드**: `LeeoMemberCard(appName:tier:)` — 홀로그램이 입혀진 카드. 유료가 된 순간의 축하 카드(`.leeoCelebrations`)에 저절로 나오므로 앱이 할 일은 없다. 설정 · 요금제 화면에 직접 놓아도 된다.
- **회원 카드** (v3.97): 요금제를 구독하거나 산 사람에게만 있고, 설정의 요금제 줄을 눌러 들어간 화면에서 보인다. 응원만 한 사람에게는 없다. 앱의 요금제 줄을 `LeeoPlanLink<Spec> { … }` 로 감싸면 끝이고, 그런 줄이 없는 앱은 `LeeoMemberCardRow<Spec>()` 한 줄을 넣는다(산 사람에게만 선다). 등급은 실버(Plus) · 골드(Pro · 30잔) · 플래티넘(Max · 100잔 · Pro+30잔), `LeeoStore` · `noteOwned` · `LeeoTipJar` 가 저절로 적는다. 자체 스토어 앱은 구독이 끝났을 때 `LeeoMembership.shared.notePlan(id: nil, name: nil)` 도 부른다.
- **내 요금제 화면** (v3.99): 카드 아래에 열린 기능들과 '요금제 보기' 가 선다. 앱이 아는 지금 요금제를 `LeeoPlan(id:name:summary:features:)` 로 넘긴다(무료면 nil) — `LeeoPlanLink<Spec>(plan) { 줄 } plans: { PaywallView() }` 또는 `LeeoMemberCardRow<Spec>(plan) { PaywallView() }`. 영수증이 아니라 앱의 판정을 따르므로 다른 쪽 앱에서 샀거나 언제나 평생 패스로 열린 사람에게도 카드가 선다. 무료인 사람의 줄은 앱이 하던 대로 페이월로 보낸다. 이미 평생을 가진 사람이 다시 연 `LeeoPaywallView` 에는 상품과 구매 단추가 서지 않는다.
- **할인 배너**: 할인 마지막 날에는 "오늘 마지막 날" 배지에 불이 붙는다. 앱이 할 일은 없다.
- **만지는 효과**: 김 서림은 문지른 자리만 맑아졌다가 몇 초 뒤 다시 서린다(뒤 화면의 단추는 그대로 눌린다). 은박은 반쯤 긁으면 다 걷히며 `onReveal` 을 한 번 부르고, 그때까지 뒤 화면을 막는다 — VoiceOver 에서는 두 번 두드리면 걷히니, 무엇이 가려졌는지 `.accessibilityLabel` 로 알려 준다. 떼어 내기 · 타서 사라지기의 `progress` 는 `withAnimation` 으로 움직인다.
- **뒤 화면을 뭉개는 효과(빗방울 · 성에)는 배경에만 건다.** 글자는 그 위에 따로 올린다 — 같이 걸면 글자도 읽을 수 없게 된다.
- **데모 앱**: `scripts/build-effects-demo.sh --install` — 모든 효과를 세기를 바꿔 가며 보는 맥 앱(`Demo/`)을 만들어 `/Applications` 에 넣고 연다.
- 동작 줄이기를 켠 사람에게는 멈춘 한 장면으로 보이고, 화면을 흔드는 것(아지랑이 · 물결)과 번쩍이는 것(번개)은 꺼진다. 저전력 모드는 초당 30장.
- 뒤 화면을 바꾸는 효과(아지랑이 · 빗방울 · 성에 · 물결)는 SwiftUI 가 그린 화면에만 듣는다. 지도 · 웹뷰 같은 UIKit 뷰는 그대로 남는다.
- 워치에는 없다. `swift build` 로 만든 빌드에는 셰이더가 없어 원래 화면 그대로 보인다(Xcode 빌드에서만 그려진다).
- 꾸밈이다. 불 · 비로만 뜻을 전하지 않는다 — 글자(핫딜, 비)가 함께 있어야 한다.
