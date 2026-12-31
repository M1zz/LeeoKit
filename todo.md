# LeeoKit todo

## 팁 감사 · 등급 승급 · 베타 초대 (v4.8, 2026-12-31)
- [x] 세 장면을 `LeeoStage` 에, 장면별 스위치 `LeeoStageSwitch.scenes` (기본은 하나도 안 켜짐)
- [x] 새 문구 9개 24개 언어
- [ ] 실기기에서 보기 — 개발자 모드 ▸ 연출 미리 보기

## 모든 피드백에 사진 (2026-12-14)
"이미지를 모든 피드백을 보낼 때 추가할 수 있게" — 인생맛집 사용자 요청(문의에도 사진을)에서
- [x] `invitesScreenshot` 모든 유형 true, 문의 · 기타용 칸 이름 · 안내(새 문자열 2개 24개 언어)
- [x] `LeeoFeedbackConfig.acceptsScreenshots` 기본 true — 사진 필드가 없는 컨테이너는 `submit` 이 사진만 빼고 다시 보내므로 글은 늘 간다. README · BUG_CATEGORIES 고침
- [x] `swift test` 415개 통과
- [x] 커밋 · 태그 v3.75.0
- [ ] macOS 피드백 화면에는 아직 사진 칸이 없다(`#if canImport(UIKit)`)

## 베타 테스터 모집 (2026-12-14)
- [x] `LeeoBetaConfig` (계약 `beta`), 모집 조건 순수 함수 `LeeoBeta.invites`, TestFlight 빌드 판별(`bootstrap` 이 미리 묻는다)
- [x] 지원 칸에 `LeeoBetaRow` — 모집 화면 · 테스터 안내 · 배지, 새 문자열 21개 23개 언어, 시험 6개
- [x] 조건이 맞는 사람에게 한 번 가운데 카드로 제안(`LeeoBetaInviteHost`)
- [x] 먼저 꺼내는 카드 꼴 통일(`LeeoPromptCard`): Siri 소개 · 새 버전 · 앱 추천을 아래 작은 카드에서 가운데 카드로, 공지 · 축하 · 응원 부탁도 같은 틀 · 글씨(.title2 / .body, 버튼 50pt)
- [ ] 실기기에서 카드 하나씩 확인(아이폰 · 아이패드 · 맥 · 큰 글씨)
- [ ] PR 머지 · 태그 v3.74.0
- [ ] 앱마다 TestFlight 공개 링크를 만들어 `beta` 에 적기 (시범 앱 하나부터)
- [ ] 실기기: App Store 빌드에서 모집 줄, TestFlight 빌드에서 테스터 줄이 서는지

## 선물 받기를 App Store 오퍼 코드로 — 3.1.1 리젝 대응 1단계 (2026-11-05)

> 계기: 소모성 선물 상품 → LeeoKit 코드 → 받는 앱이 코드로 Pro 를 연다. 심사가 "자체 방법으로 기능을 연다"(3.1.1)로 거듭 리젝.
> 2025-10 부터 비소모성에도 오퍼 코드가 되고, 2026-03-26 부터 IAP 프로모 코드는 새로 못 만든다.

- [x] `LeeoGiftConfig.sellsGifts` (기본 false): 꺼져 있으면 선물 판매 · LeeoKit 코드 입력칸이 없다. `purchase` 도 막음
- [x] `LeeoGiftRedeemView`: 기본은 "App Store 코드 넣기" → `offerCodeRedemption` 시트(iOS · macOS 15+, macOS 14 는 App Store 링크). 닫히면 `checkOwnership(retry:)` 로 `grantsProductID` 를 정식으로 가졌는지 보고 "열렸어요"
- [x] `LeeoGiftStore.canRedeem` · `ownsGrantedProduct` · `checkOwnership()`. `isAvailable` 은 이제 "팔 수 있는가"(sellsGifts && 상품)
- [x] 이미 받은 선물(`redeemed`) · 코드를 못 만든 결제(`resumePending`)는 그대로 처리
- [x] 새 문자열 2개 23개 언어, "App Store" 가 줄 끝에서 갈리지 않게 붙는 공백
- [x] 골드위크(로컬 LeeoKit)로 설정 → 선물 코드 입력 → 시트까지 시뮬레이터 확인. 시트는 시뮬레이터에서 빈 화면(실기기 필요)
- [ ] 앱마다: 설정의 선물 칸 조건을 `isAvailable`(보내기) · `canRedeem`(받기)으로 나누기 — 안 고치면 판매가 꺼져 선물 칸이 통째로 숨는다
- [ ] 이미 "오퍼 코드 사용" 줄이 있는 앱(골드위크 등)은 같은 시트가 두 줄 — 하나로 합치기
- [ ] App Store Connect: 앱마다 Pro 비소모성에 오퍼 코드 만들기(일회용 코드 또는 사용자 지정 코드)
- [x] 2단계: 돈 내고 사 주는 선물을 서버 없이 — 공개 DB 오퍼 코드 묶음(`LeeoOfferCodePool`, 앱마다 100장). 산 사람 앱이 한 장 가져가(가져감 · 발급 기록으로 한 장은 한 결제만, 같은 결제는 어느 기기에서나 같은 코드) App Store 사용 링크로 공유. 묶음이 비면 결제를 끝내지 않고 "준비 중"
- [x] 보내기 화면 문구를 링크 흐름으로(11개 문구 23개 언어), 받기 화면의 LeeoKit 코드 칸은 더 안 띄움. 시험 7개(전체 239개)
- [x] 뚫리면 묶음에 남은 만큼(많아야 100장) 잃는 것을 받아들이기로 함(2026-11-05, 사용자 결정)
- [ ] Apple 약관: 오퍼 코드를 돈 받고 건네도 되는지 확인
- [ ] CloudKit Dashboard: 개발 환경에서 한 번 채우고 한 번 사서 `LeeoOfferCode` · `LeeoOfferCodeClaim` 생성, 두 타입 `bundleId` Queryable, Production 배포
- [ ] 실기기: 사용 링크(`ctx=offercodes&id=…&code=…`)가 비소모성 오퍼 코드에서 코드 채워진 창을 여는지
- [ ] 앱마다 `sellsGifts: true` 는 묶음을 채우고 위 셋을 확인한 뒤에


## 답장이 왔다고 사용자에게 알리기 (2026-11-04)

> 계기: 답장은 설정 > 보낸 의견에만 있어서, 설정에 안 들어가는 사람은 답장이 와도 몰랐다.

- [x] `.leeoFeedbackReplyNotice(Spec.self)`: 앞으로 올 때마다 설정 배지와 같은 기준(안 읽은 답장)이면 보낸 의견 시트. 로컬 알림을 받았어도 안 읽었으면 뜸. 서버 읽기만 10분 간격
- [x] `.leeoFeedbackReplyRefresh(Spec.self)` (Scene): BGAppRefresh `com.leeokit.feedback.replies` → 새 답장 로컬 알림. 알림을 이미 허락한 앱만, 뒤로 갈 때 예약
- [x] 같은 답장 두 번 알리지 않기(피드백 id → 알린 답장 글), 고친 답장은 다시 · `LeeoReplyNoticePolicy` 시험 3개
- [x] 새 문자열 2개 23개 언어 (check-l10n 0)
- [ ] 앱마다 붙이기: 루트 뷰에 modifier, Scene 에 refresh, Info.plist 두 항목
- [ ] 알림을 눌렀을 때 보낸 의견 화면으로 바로 가기(지금은 앱이 열리면 1번 시트가 뜨는 것으로 대신)
- [ ] 참고: `APPLICATION_EXTENSION_API_ONLY=YES` iOS 빌드가 `LeeoTipJarView` 의 `UIApplication.shared` · 대체 아이콘 때문에 깨져 있음(이번 작업 전부터)


## 완료: 하루 한 번 app_open 과 익스텐션용 크래시 루프 가드 (v3.12 예정, 태그 전)

> 계기 1: 허브의 DAU·잔존과 곧 붙일 버전별 안정성 카드가 `app_open` 으로 "그날 왔다"를 센다.
> ClipKeyboard·WeekBlocks·ScheduleDensity 는 직접 보내고 있었지만 BurningParchment·
> FootprintDiary·SkyDex·SlideSnap 은 한 번도 안 보냈다.
> 계기 2: ClipKeyboard 키보드 익스텐션이 뜰 때마다 죽었다. 본 앱의 LaunchGuard 는
> 익스텐션을 지켜 주지 못했고, 사용자는 재설치 전까지 갇혀 있었다.

- [x] `LeeoUsageReporter`: `report()` 와 활성화 감시(`observeAppActivation`)가 `app_open` 을
      하루 한 번 보낸다. `logEvent("app_open")` 수동 호출도 같은 도장을 지나 두 번 세지 않는다
- [x] 부트스트랩은 `init()` 에서 보내지 않고 활성화 알림에 맡긴다(백그라운드 실행 오집계 방지)
- [x] 끄는 손잡이 `LeeoAppSpec.sendsDailyAppOpen` (기본 켬) / 리포터 생성자 인자
- [x] `LeeoCrashLoopGuard` + `LeeoCrashLoopPolicy`(순수 함수), `launch_incomplete:<name>` 보고
- [x] 패키지 전체가 `APPLICATION_EXTENSION_API_ONLY=YES` 로 컴파일되게 (`openURL` 환경값으로 교체,
      `openWriteReview` · `enableNewFeedbackNotifications` 는 익스텐션에서 unavailable 표시)
- [x] 테스트 21개 추가 (전체 119개 통과, macOS `swift test` · iOS 시뮬레이터)
- [ ] 태그(v3.12.0) 뒤: ClipKeyboard 키보드 익스텐션에 가드 적용, 본 앱에서 보고
- [ ] 태그 뒤: 앱별 자체 `app_open` 쓰로틀은 급하지 않다. 그 앱을 만질 때 걷어낸다

## 완료: CloudKit 조회를 페이지로 나눠 받기 (v3.3)

> 계기: ClipKeyboard 사용 통계가 설치 900건에서 통째로 죽었다.
> `Your request contains 900 items which is more than the maximum number of
> items in a single request (400)` — CloudKit은 한 요청에 400개가 상한인데
> `fetchSnapshots(limit: 1000)` 이 그걸 한 방에 요구하고 있었다.
> 데이터가 늘면 언젠가 반드시 터지는 자리였고, 실제로 터졌다.

- [x] `LeeoCloudPage.collect` — 커서로 200건씩 이어 받는 공용 조회.
      한 요청 크기(`size`)와 전체 상한(`limit`)을 분리해서, 상한을 올려도 요청은 안 커진다
- [x] 페이지가 도착할 때마다 `onPage`로 "지금까지"를 넘긴다 → 화면이 자라면서 채워진다.
      900건을 다 받을 때까지 빈 화면을 보고 있지 않아도 된다
- [x] 중간 페이지가 실패하면 거기까지를 결과로 돌려준다. **첫 페이지부터** 실패했을 때만
      throw — 권한/스키마 문제는 말해야 하지만, 그 외에는 부분이라도 숫자를 보여주는 게 낫다
- [x] `LeeoUsageReporter.fetchSnapshots(limit:onPage:)` · `LeeoFeedbackService.fetchAll` ·
      `LeeoDiagnosticsReader.fetch` 셋 다 같은 방식으로 교체 (뒤 둘은 기본값이 100·200이라
      아직 안 터졌을 뿐, 같은 지뢰였다)
- [x] `LeeoCloudProgress` / `LeeoCloudStop` — 데이터와 함께 **어디까지 왔고 왜 멈췄는지**를
      넘긴다. 나눠 받기 시작하면 화면에 새 의무가 생긴다: 낮은 숫자가 "아직 받는 중"인지
      "원래 그만큼"인지 "중간에 끊긴 것"인지 사람이 구분할 수 없다. 셋은 할 일이 다르다 —
      기다리기 / 그대로 믿기 / 다시 받기
- [x] `LeeoUsageStatsView` — 부분 결과 + 에러를 **함께** 보여준다. 예전엔 에러가 나면
      받아 둔 숫자까지 화면에서 사라졌다. 받는 중엔 "불러오는 중… N건 (M페이지)",
      끝나면 "전부 불러왔어요 (9:13 기준)" 또는 상한/중단 사유를 명시


## 완료: 성숙도 계약 레이어 (v3.0)

> 목표: **"LeeoKit을 import했다면 그 앱은 성숙한 서비스다"** 가 참이 되도록,
> 앱마다 매번 다시 고민하던 판단을 계약(타입)으로 묶는다.
> 구현체(페이월 레이아웃 등)가 아니라 **판단 로직 + 제약**만 담당한다.

- [x] `LeeoMonetization` — 수익모델을 선언으로 치환 (페이월 필요 여부가 판단이 아니라 타입)
      · 구독은 `termsURL` 이 옵셔널이 아니라 약관 없이는 컴파일 불가
      · `paywallConfig(legal:)` 로 `LeeoPaywallConfig` 자동 유도
- [x] `LeeoGatePolicy` / `LeeoGate` — "지금 페이월을 띄워야 하나" 순수 판정 함수
      · 무료 한도 · 프로 전용 · 사전 경고(`warnWhenRemaining`) · 체험(`LeeoTrial`)
      · `LeeoStore.gate` 로 권한과 자동 결합
- [x] `LeeoLegalConfig` — 개인정보·지원·약관·데이터삭제 링크를 계약 필수 항목으로
      · `LeeoSupportSection` 이 설정 화면에 링크 행을 자동 노출
- [x] `LeeoAnalytics` — SDK 결합 없는 싱크 프로토콜 + 이벤트 규약 (기본 no-op)
      · 페이월 노출·구매 시작/성공/실패/복원을 LeeoKit 이 스스로 발화
- [x] `LeeoCapability` / `LeeoCapabilities` — 완성도 체크리스트 52항목을 코드 선언으로
      · `.implemented` / `.notApplicable(이유 필수)` / `.unknown` 3분법
- [x] `LeeoManifest` — 선언을 JSON으로 내보내 포트폴리오 탐색기가 추정 대신 실측하게
- [x] `LeeoPreflight` — 컴파일로 못 잡는 것을 DEBUG 런타임/테스트에서 감사
- [x] `LeeoKit.bootstrap(_:)` — 계약을 실제로 켜는 한 줄 (사용량·분석·진단·플래그·감사)
- [x] `LeeoAppSpec` 확장 (`legal`·`monetization` 필수, `paywall` 파생화)
- [x] 순수 로직 단위 테스트 34개 추가 (전체 68개 통과)
- [x] README / OPERATING_POLICY 갱신 (§0-1 계약 레이어는 세 번 규칙 예외)

## 다음 (필요해질 때만 — 로드맵 아님)

- [ ] 매니페스트 추출 실행 경로 — 앱 테스트 타깃에서 JSON을 뽑아 파일로 떨구기
- [ ] `docs/portfolio-explorer.html` 이 매니페스트 JSON을 읽도록 수정
      (현재는 소스 grep 추정 — 46개 중 21개만 스캔됨)
- [ ] 첫 실제 앱 마이그레이션 — 다음에 유료 앱을 만질 때 그 앱 안에서 2.0 적용
- [ ] `LeeoEvent` 발화 지점 확대 (피드백 제출·만족도 프롬프트 노출)

## 진행: 언제나 평생 패스 앱 목록 (태그 전)

- [x] `LeeoForeverPassApps` (내장 + `pass-apps.json`), `LeeoForeverPassAppList`, 패스 화면 · 페이월 문구 교체, 23개 언어, 시험
- [ ] 커밋 · 태그 뒤 앱마다 LeeoKit 올리기
- [ ] 두번알림 · 무지개 공방: 패스 넣은 버전이 스토어에 나가면 `pass-apps.json` 에 더한다

## 완료: 백업 금고 LeeoVault (v3.30)

> 계기: "사용자의 데이터가 절대로 날아가면 안 된다. 날아가도 다시 살릴 안전망을 별도의 저장공간에."
> 앱마다 백업이 제각각(3개 앱만 내보내기)이었고, 구조 이전이 어긋나면 되돌릴 길이 없었다.

- [x] 이 기기: 매일 · 업데이트 직전(저장소 열기 전) 복제 백업, 종류별 보관 개수
- [x] 복원은 다음 실행 맨 처음에, 직전 상태를 먼저 떠 두고 실패하면 되돌린다
- [x] iCloud private DB 칸 3개 돌려쓰기 · 파일 내보내기/가져오기 (.leeobackup)
- [x] `LeeoSupportSection` 에 "백업 및 복원" 행, 23개 언어
- [x] 테스트 7개 (백업→복원 · 제외 폴더 · 복원 되돌리기 · 묶음 왕복 · 깨진 파일 · 보관 개수 · 없던 폴더)
- [x] 앱 48개에 적용: 저장소보다 먼저 켜기, 설정에 "백업 및 복원" 행, 빌드 확인 후 커밋·푸시
- [x] 데이터 안전 점검 · 서비스 숙성도가 금고를 알아본다 (데이터 있는 앱 전부 자동 백업 ✓)
- [ ] 사람: 피드백 허브 컨테이너에 `LeeoBackup` 스키마 Production 배포 (docs/VAULT.md)

## 앱 안에서 언어 고르기 — 인생맛집 사용자 피드백 (2026-11-26)

> "기기는 영어지만 앱은 한국어로 쓰고 싶다" — iOS 설정의 앱별 언어 칸은 선호 언어가 둘 이상일 때만 보여 못 찾는다.

- [x] `LeeoAppLanguage`(고르기 · 기기 언어 풀기 · 언어 이름) · `LeeoLanguageLink` · `LeeoLanguageView`. 값은 앱 도메인 `AppleLanguages`
- [x] 고른 언어가 이번 실행과 다르면 "앱을 다시 열면 바뀌어요" + 닫는 방법, iOS 설정 버튼
- [x] 새 문구 6개 23개 언어
- [ ] 실기기: 고른 뒤 다시 열어 앱 · LeeoKit 문구가 같이 바뀌는지, '기기 설정 따르기' 로 돌아오는지
