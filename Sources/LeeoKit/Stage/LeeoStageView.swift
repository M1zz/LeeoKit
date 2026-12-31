//
//  LeeoStageView.swift
//  LeeoKit
//
//  3D 연출(`LeeoStage`)을 화면에 올린다. 무대가 화면을 덮고, 정해진 시각에 글과 단추가 올라온다.
//
//      .overlay {
//          if playing {
//              LeeoStageScreen(kind: .gift(app: "클립키보드", tier: "Pro", grade: .gold),
//                              title: "선물받은 Pro가 열렸어요", button: "좋아요") { playing = false }
//          }
//      }
//
//  - 화면을 누르면 끝 장면으로 건너뛴다. 단추가 없는 연출은 한 번 더 누르면 닫힌다.
//  - `closeAfter` 를 주면 끝난 뒤 그만큼 지나 저절로 닫힌다.
//  - 동작 줄이기를 켠 사람에게는 띄우지 않는다 — `LeeoStagePolicy.plays(_:reduceMotion:)` 로 묻고, 아니면 예전 화면을 보여 준다.
//

import SwiftUI

/// 3D 연출의 장면. 앱이 쓸 것만 골라 켠다.
public enum LeeoStageScene: CaseIterable, Sendable {
    /// 유료가 됨
    case celebrate
    /// 답장 도착
    case reply
    /// 의견 보내기
    case send
    /// 선물 열기
    case gift
    /// 앞으로 만들 기능
    case roadmap
    /// 팁 감사 — 엔딩 크레딧
    case tipThanks
    /// 등급 승급 — 카드가 녹아 새 금속이 된다
    case gradeUp
    /// 베타 초대 — 입장권
    case betaWelcome
}

/// 3D 연출을 켤지 — 앱이 정한다.
public enum LeeoStageSwitch {
    /// 켠 장면들. **기본은 하나도 없음** — 켜지 않은 장면은 예전 화면 그대로다.
    /// 앱이 시작할 때 `LeeoStageSwitch.scenes = [.tipThanks, .gradeUp, .betaWelcome]` 한 줄.
    /// 개발자 모드의 "연출 미리 보기" 는 이 값과 상관없이 튼다.
    @MainActor public static var scenes: Set<LeeoStageScene> = []

    /// 모든 장면을 한꺼번에 켜고 끈다.
    @MainActor public static var isOn: Bool {
        get { scenes.count == LeeoStageScene.allCases.count }
        set { scenes = newValue ? Set(LeeoStageScene.allCases) : [] }
    }
}

/// 연출을 띄울 수 있는 기기 · 설정인가. 손목 · 비전에는 무대가 없다.
enum LeeoStagePolicy {
    @MainActor static func plays(_ scene: LeeoStageScene, reduceMotion: Bool) -> Bool {
        #if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
        return LeeoStageSwitch.scenes.contains(scene) && !reduceMotion
        #else
        return false
        #endif
    }
}

#if canImport(SceneKit) && !os(watchOS) && !os(visionOS)
import SceneKit

// MARK: - 시계

/// 화면이 한 장 그려질 때마다 시각을 올리고 그 시각의 장면을 놓는다.
final class LeeoStageDriver: NSObject, SCNSceneRendererDelegate {
    let stage: LeeoStage
    /// 끝난 뒤 이만큼 지나면 `onEnd`. nil 이면 부르지 않는다.
    let closeAfter: Float?
    var onText: (() -> Void)?
    var onEnd: (() -> Void)?
    /// 화면을 눌렀다 — 끝 장면으로.
    var skip = false
    private(set) var t: Float = 0
    private var last: TimeInterval?
    private var textFired = false, endFired = false

    init(_ stage: LeeoStage, closeAfter: Float?) {
        self.stage = stage
        self.closeAfter = closeAfter
    }

    var finished: Bool { t >= stage.kind.duration }

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(min(0.1, max(0, time - (last ?? time))))
        last = time
        let kind = stage.kind
        if skip {
            skip = false
            t = max(t, kind.duration - kind.fadeOut)
        }
        t = min(t + dt, kind.duration + 600)
        if t > kind.duration - 1.2 { stage.idle += dt }
        let lean = LeeoMotion.shared.lean
        stage.lean += (SIMD2(Float(lean.width), Float(lean.height)) - stage.lean) * (1 - exp(-dt * 7))
        stage.draw(t)
        if !textFired, t >= kind.textAt {
            textFired = true
            DispatchQueue.main.async { [onText] in onText?() }
        }
        if !endFired, let closeAfter, t >= kind.duration - kind.fadeOut + closeAfter {
            endFired = true
            DispatchQueue.main.async { [onEnd] in onEnd?() }
        }
    }
}

// MARK: - 3D 화면

#if canImport(UIKit)
private typealias LeeoStageRepresentable = UIViewRepresentable
#else
private typealias LeeoStageRepresentable = NSViewRepresentable
#endif

private struct LeeoStageCanvas: LeeoStageRepresentable {
    let driver: LeeoStageDriver

    private func make() -> SCNView {
        let view = SCNView()
        view.scene = driver.stage.scene
        view.pointOfView = driver.stage.cam
        view.delegate = driver
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.rendersContinuously = true
        view.isPlaying = true
        view.allowsCameraControl = false
        #if canImport(UIKit)
        view.backgroundColor = UIColor(red: 0.028, green: 0.022, blue: 0.026, alpha: 1)
        view.isUserInteractionEnabled = false
        #else
        view.backgroundColor = NSColor(red: 0.028, green: 0.022, blue: 0.026, alpha: 1)
        #endif
        return view
    }

    #if canImport(UIKit)
    func makeUIView(context: Context) -> SCNView { make() }
    func updateUIView(_ view: SCNView, context: Context) {}
    static func dismantleUIView(_ view: SCNView, coordinator: ()) { view.isPlaying = false; view.delegate = nil }
    #else
    func makeNSView(context: Context) -> SCNView { make() }
    func updateNSView(_ view: SCNView, context: Context) {}
    static func dismantleNSView(_ view: SCNView, coordinator: ()) { view.isPlaying = false; view.delegate = nil }
    #endif
}

// MARK: - 화면

struct LeeoStageScreen: View {
    let kind: LeeoStageKind
    var title: String?
    var lines: [String] = []
    var button: String?
    /// 끝난 뒤 이만큼(초) 지나면 저절로 닫는다. nil 이면 단추나 누름을 기다린다.
    var closeAfter: Double?
    let onClose: () -> Void

    @State private var driver: LeeoStageDriver?
    @State private var shown = false
    @State private var texts = false
    @State private var closing = false

    private static let dark = Color(red: 0.028, green: 0.022, blue: 0.026)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                Self.dark.ignoresSafeArea()
                if let driver {
                    LeeoStageCanvas(driver: driver)
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                }
                VStack(spacing: 10) {
                    if let title {
                        Text(title)
                            .font(.title.bold())
                            .foregroundStyle(.white)
                            .accessibilityAddTraits(.isHeader)
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .font(index == 0 ? .body.weight(.semibold) : .body)
                            .foregroundStyle(.white.opacity(index == 0 ? 0.92 : 0.7))
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
                .padding(.top, geo.size.height * kind.textTop)
                .opacity(texts ? 1 : 0)
                .offset(y: texts ? 0 : 20)

                if let button {
                    VStack {
                        Spacer()
                        LeeoPromptButton(title: button, filled: true, action: close)
                            .frame(maxWidth: 320)
                            .padding(.horizontal, 28)
                            .padding(.bottom, 24)
                    }
                    .opacity(texts ? 1 : 0)
                    .allowsHitTesting(texts)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .opacity(shown ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            guard let driver else { return }
            if driver.finished, button == nil { close() } else { driver.skip = true }
        }
        .accessibilityAddTraits(.isModal)
        .onAppear(perform: start)
        .onDisappear { LeeoMotion.shared.end() }
    }

    private func start() {
        guard driver == nil else { return }
        LeeoMotion.shared.begin()
        let next = LeeoStageDriver(LeeoStage(kind), closeAfter: closeAfter.map(Float.init))
        next.onText = {
            withAnimation(.easeOut(duration: 0.6)) { texts = true }
            #if canImport(UIKit)
            HapticManager.shared.success()
            #endif
        }
        next.onEnd = close
        driver = next
        withAnimation(.easeInOut(duration: 0.4)) { shown = true }
    }

    private func close() {
        guard !closing else { return }
        closing = true
        let fade = max(0.25, Double(kind.fadeOut))
        withAnimation(.easeInOut(duration: fade)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + fade) { onClose() }
    }
}

// MARK: - 다시 틀어 보기 (개발자 모드)

/// 여덟 장면을 골라 다시 튼다. 설정의 개발자 모드(버전을 일곱 번 누름)에서만 보인다 — 글은 번역하지 않는다.
struct LeeoStageGallery<Spec: LeeoAppSpec>: View {
    private struct Entry: Identifiable {
        let id: String
        let kind: LeeoStageKind
        var title: String?
        var lines: [String] = []
        var button: String?
        var closeAfter: Double?
    }

    @State private var playing: Entry?

    @MainActor private var entries: [Entry] {
        let app = Spec.displayName, grade = LeeoMembership.shared.grade ?? .gold
        let ok = L("좋아요", comment: "Celebration: close button")
        let moment = LeeoCelebrationMoment.upgraded(tier: "Pro")
        return [
            Entry(id: "축하", kind: .celebrate(app: app, tier: "Pro", grade: grade), title: moment.title, lines: moment.lines, button: ok),
            Entry(id: "답장 도착", kind: .reply(lines: ["안녕하세요,", "보내 주신 의견 잘 읽었어요.", "말씀하신 기능은", "다음 업데이트에 넣을게요.", "고맙습니다."]),
                  title: L("개발자가 답장을 보냈어요", comment: "Feedback reply notification title"), closeAfter: 2.2),
            Entry(id: "의견 보내기", kind: .send(lines: ["이런 기능이 있으면", "좋겠어요.", "잘 쓰고 있습니다!"]),
                  title: L("피드백을 보냈습니다!\n소중한 의견 감사합니다 🙏", comment: "Feedback sent confirmation message"), closeAfter: 1.6),
            Entry(id: "선물 열기", kind: .gift(app: app, tier: "Pro", grade: grade),
                  title: L("선물받은 Pro가 열렸어요", comment: "Gift: redeem success title"), button: ok),
            Entry(id: "앞으로 만들 기능", kind: .roadmap(title: LeeoRoadmapText.entry, frames: LeeoRoadmapFilm.frames(Spec.roadmap)), closeAfter: 0),
            Entry(id: "팁 감사", kind: .tip(credits: .thanks), title: LeeoCelebrationMoment.donated.title,
                  lines: LeeoCelebrationMoment.donated.lines, button: ok),
            Entry(id: "등급 승급", kind: .gradeUp(app: app, fromTier: "Plus", from: .silver, tier: "Pro", to: .gold),
                  title: LeeoGradeRise.title(.gold), lines: moment.lines, button: ok),
            Entry(id: "베타 초대", kind: .beta(app: app, title: LeeoBetaText.tester, stub: LeeoBetaText.ticketStub),
                  title: LeeoBetaText.welcome, lines: [LeeoBetaText.benefitEarly], button: ok)
        ]
    }

    var body: some View {
        List {
            Section {
                ForEach(entries) { entry in
                    Button { playing = entry } label: { Text(verbatim: entry.id).font(.body) }
                }
            }
            Section {
                NavigationLink { LeeoInteractionGallery() } label: { Text(verbatim: "인터랙션 아홉 가지").font(.body) }
            }
        }
        .navigationTitle(Text(verbatim: "연출 미리 보기"))
        .overlay {
            if let playing {
                LeeoStageScreen(kind: playing.kind, title: playing.title, lines: playing.lines, button: playing.button,
                                closeAfter: playing.closeAfter) { self.playing = nil }
                    .id(playing.id)
            }
        }
        .leeoStageHidesBarIfPlaying(playing != nil)
    }
}
#endif

extension View {
    /// 연출이 화면을 덮는 동안 위쪽 막대를 감춘다 — 밀어 넣은 화면 안에서 띄울 때.
    @ViewBuilder func leeoStageHidesBarIfPlaying(_ hidden: Bool) -> some View {
        #if os(iOS)
        toolbar(hidden ? .hidden : .automatic, for: .navigationBar)
        #else
        self
        #endif
    }
}
