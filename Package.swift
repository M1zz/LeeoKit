// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LeeoKit",
    // 기기 언어가 이 패키지가 가진 어느 언어도 아닐 때(독일어 등) 떨어지는 언어.
    // 원문은 한국어(카탈로그 sourceLanguage = ko)지만 여기는 en 이어야 한다 — ko로 두면
    // 외국 사용자에게 한국어가 뜬다. 대신 카탈로그에 ko 값을 명시해 둬야 ko.lproj가
    // 만들어진다 (→ scripts/fill-source-ko.py). 안 그러면 한국어 사용자가 영어를 본다.
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .macCatalyst(.v17),
        .watchOS(.v10),
        .visionOS(.v1)
    ],
    products: [
        .library(name: "LeeoKit", targets: ["LeeoKit"]),
        // 익스텐션(키보드·위젯·공유)용 가벼운 바닥. 시스템 프레임워크만 쓰고 리소스 번들이 없다.
        // LeeoKit 이 다시 내보내므로 본 앱은 `import LeeoKit` 그대로 둔다.
        .library(name: "LeeoCore", targets: ["LeeoCore"]),
        // 나라별 공휴일. 쓰는 앱만 따로 연결한다 — LeeoKit 은 다시 내보내지 않는다.
        .library(name: "LeeoHolidays", targets: ["LeeoHolidays"])
    ],
    targets: [
        // ⚠️ LeeoCore 에는 다른 LeeoKit 코드에 기대는 것을 넣지 않는다. 넣는 순간 익스텐션이 다시 무거워진다.
        .target(name: "LeeoCore"),
        .target(name: "LeeoHolidays"),
        .target(
            name: "LeeoKit",
            dependencies: ["LeeoCore"],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "LeeoKitTests", dependencies: ["LeeoKit", "LeeoCore"]),
        .testTarget(name: "LeeoHolidaysTests", dependencies: ["LeeoHolidays"])
    ]
)
