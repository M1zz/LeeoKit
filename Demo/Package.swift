// swift-tools-version:5.9
// LeeoKit 효과를 한자리에서 보는 맥 데모 앱. 만들기: scripts/build-effects-demo.sh
import PackageDescription

let package = Package(
    name: "LeeoEffectsDemo",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "LeeoKit", path: "..")],
    targets: [.executableTarget(name: "LeeoEffectsDemo", dependencies: ["LeeoKit"],
                               resources: [.process("Resources")])]
)
