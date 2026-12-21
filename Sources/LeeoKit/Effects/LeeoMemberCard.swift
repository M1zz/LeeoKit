//
//  LeeoMemberCard.swift
//  LeeoKit
//
//  유료 회원 카드 — 홀로그램 포일이 입혀져 있고, 폰을 기울이면 카드가 따라 기울며 빛이 흐른다.
//
//      LeeoMemberCard(appName: "클립키보드", tier: "Pro", grade: .gold)
//
//  등급(`LeeoCardGrade` — 브론즈 · 실버 · 골드 · 플래티넘)이 금속 바탕과 포일 세기를 정한다(→ LeeoMembership.swift).
//
//  유료가 된 순간의 축하 카드(`.leeoCelebrations`)에 저절로 나온다. 설정 · 요금제 화면에 직접 놓아도 된다.
//  기울기는 아이폰 · 아이패드의 움직임 센서에서 읽는다(권한을 묻지 않는다). 센서가 없는 기기(맥 · 비전)에서는
//  저절로 천천히 흔들린다. 동작 줄이기를 켠 사람에게는 멈춘 한 장면이다.
//

import SwiftUI
#if os(iOS)
import CoreMotion
#endif

#if !os(watchOS)

// MARK: - 기울기

/// 기기를 기울인 정도. 화면에 포일이 보이는 동안에만 센서를 켠다.
final class LeeoMotion {
    static let shared = LeeoMotion()

    /// 편하게 쥔 자세에서 얼마나 기울였나(가로 · 세로 −1...1). 센서가 없으면 늘 0.
    private(set) var lean: CGSize = .zero

    #if os(iOS)
    private let manager = CMMotionManager()
    private var users = 0
    /// 쥐고 있는 자세. 천천히 지금 자세를 따라가서, 어떤 각도로 들고 있어도 곧 그 자세가 가운데가 된다.
    private var rest: CGSize?

    func begin() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            let now = CGSize(width: gravity.x, height: -gravity.y)
            let held = self.rest ?? now
            let next = CGSize(width: held.width + (now.width - held.width) * 0.006,
                              height: held.height + (now.height - held.height) * 0.006)
            self.rest = next
            self.lean = CGSize(width: min(max((now.width - next.width) * 3, -1), 1),
                               height: min(max((now.height - next.height) * 3, -1), 1))
        }
    }

    func end() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        rest = nil
        lean = .zero
    }
    #else
    func begin() {}
    func end() {}
    #endif

    /// 지금 포일에 넣을 기울기 — 기기 기울기에, 가만히 둬도 살아 있게 하는 느린 흔들림을 더한다.
    func lean(at time: Float) -> CGSize {
        let t = Double(time)
        #if os(iOS)
        let sway = manager.isDeviceMotionAvailable ? 0.18 : 1.0
        #else
        let sway = 1.0
        #endif
        return CGSize(width: min(max(lean.width + sin(t * 0.8) * 0.6 * sway, -1), 1),
                      height: min(max(lean.height + cos(t * 0.6) * 0.5 * sway, -1), 1))
    }
}

/// 흐르는 시간과 지금 기울기를 함께 대 준다.
struct LeeoTiltClock<Content: View>: View {
    @ViewBuilder let content: (Float, CGSize) -> Content

    var body: some View {
        LeeoEffectClock(stillAt: 1) { time in
            content(time, LeeoMotion.shared.lean(at: time))
        }
        .onAppear { LeeoMotion.shared.begin() }
        .onDisappear { LeeoMotion.shared.end() }
    }
}

// MARK: - 카드

/// 유료 회원 카드. 폭은 주는 대로 차고, 높이는 카드 비율로 정해진다.
public struct LeeoMemberCard: View {
    let appName: String
    let tier: String
    let grade: LeeoCardGrade
    let caption: String?

    /// - Parameters:
    ///   - appName: 카드 위쪽에 적는 앱 이름.
    ///   - tier: 가운데 큰 글자(요금제 이름 Pro · Plus, 응원만 했으면 "고마운 사람").
    ///   - grade: 카드 금속. 정하지 않으면 지금 내 등급, 그것도 없으면 골드.
    ///   - caption: 아래 작은 글자(응원 단계 이름 등).
    @MainActor
    public init(appName: String, tier: String, grade: LeeoCardGrade? = nil, caption: String? = nil) {
        self.appName = appName
        self.tier = tier
        self.grade = grade ?? LeeoMembership.shared.grade ?? .gold
        self.caption = caption
    }

    public var body: some View {
        Group {
            if LeeoShader.isAvailable {
                LeeoTiltClock { _, lean in
                    face
                        .leeoFoil(level: grade.foil, tilt: lean)
                        .overlay { labels }
                        .rotation3DEffect(.degrees(Double(lean.width) * 9), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .rotation3DEffect(.degrees(Double(lean.height) * -9), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
                }
            } else {
                face.overlay { labels }
            }
        }
        .aspectRatio(1.586, contentMode: .fit)
        .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([appName, grade.title, tier, caption].compactMap { $0 }.joined(separator: ", "))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    /// 포일이 입혀지는 바탕 — 등급의 금속.
    private var face: some View {
        shape
            .fill(LinearGradient(colors: grade.metal, startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay { shape.strokeBorder(.white.opacity(0.28), lineWidth: 1) }
    }

    /// 글자는 포일 위에 따로 얹는다 — 무지개가 글자를 물들이지 않게.
    private var labels: some View {
        VStack(alignment: .leading) {
            HStack(alignment: .top) {
                Text(appName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    LeeoDrawnMark(kind: .star, size: 26)
                    Text(grade.title.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(1.5)
                }
            }
            Spacer(minLength: 0)
            Text(tier)
                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let caption {
                Text(caption)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        .padding(16)
    }
}

#if DEBUG
#Preview("회원 카드") {
    LeeoMemberCard(appName: "클립키보드", tier: "Pro")
        .frame(width: 280)
        .padding(40)
}
#endif
#endif
