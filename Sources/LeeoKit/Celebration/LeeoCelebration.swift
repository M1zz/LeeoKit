//
//  LeeoCelebration.swift
//  LeeoKit
//
//  **돈을 낸 순간에만, 한 번 축하한다.** 무료 사용자에게는 아무것도 띄우지 않는다.
//
//  - 방금 유료가 됐다(구매 · 선물 코드 · 등급 올림) → 콘페티 + "축하합니다! 이제 Pro입니다"
//  - 방금 팁(도네이션)을 보냈다                       → 콘페티 + "감사합니다! 보내 주신 응원으로 계속 다듬을게요."
//
//  이미 유료인 사람이 업데이트 · 새 기기 · 복원으로 다시 열었을 때는 띄우지 않는다 — 그건 새로 낸 게 아니다.
//  콘페티는 띄울 때마다 색 묶음 · 모양이 무작위로 바뀌고, 천천히 부드럽게 내린다(`LeeoConfetti`).
//
//  판정은 `LeeoStore`(결제) · `LeeoTipJar`(팁)가 알아서 한다. 앱이 할 일은 루트 화면에 한 줄뿐이다:
//
//      ContentView()
//          .leeoCelebrations(appName: MyAppSpec.displayName)
//

import SwiftUI

// MARK: - 순간

public enum LeeoCelebrationMoment: Equatable, Sendable {
    /// 앱을 쓰는 중에 유료 등급이 생겼거나 올랐다.
    case upgraded(tier: String)
    /// 팁(도네이션)을 보냈다.
    case donated

    /// 한꺼번에 오면 높은 쪽이 이긴다.
    var rank: Int {
        switch self {
        case .upgraded: return 1
        case .donated: return 0
        }
    }

    var symbol: String {
        switch self {
        case .upgraded: return "sparkles"
        case .donated: return "heart.fill"
        }
    }

    var title: String {
        switch self {
        case .upgraded: return L("축하합니다!", comment: "Celebration: title right after becoming a paid user")
        case .donated: return L("감사합니다!", comment: "Celebration: title thanking a paid user")
        }
    }

    var lines: [String] {
        switch self {
        case .upgraded(let tier):
            return [String(format: L("이제 %@입니다", comment: "Celebration: you are now on this plan. %@ = plan name such as Pro or Plus"), tier),
                    L("응원해 주셔서 고마워요.", comment: "Celebration: thanks for supporting, under the plan line")]
        case .donated:
            return [L("보내 주신 응원으로 계속 다듬을게요.", comment: "Tip ask sheet: thanks body, the developer will keep improving the app")]
        }
    }
}

// MARK: - 판정

@MainActor
public final class LeeoCelebration: ObservableObject {
    public static let shared = LeeoCelebration()

    /// 지금 보여 줄 순간. 닫으면 nil.
    @Published public private(set) var current: LeeoCelebrationMoment?

    /// 한 실행 안에서 이미 축하한 등급 — 스토어가 여럿이어도 한 번만.
    private var upgradedThisRun: Set<String> = []

    init() {}

    private func show(_ moment: LeeoCelebrationMoment) {
        if let current, current.rank > moment.rank { return }
        current = moment
    }

    /// 유료 등급을 알려 준다. `LeeoStore` 를 쓰면 저절로 불린다 — 자체 스토어를 쓰는 앱만 권한을 다시 읽은 뒤 부른다.
    /// `justNow` 일 때만(이 실행에서 생겼거나 올랐을 때) 축하한다. 이미 유료였으면 아무것도 띄우지 않는다.
    /// TestFlight · 개발 강제 해제처럼 산 게 아닌 권한으로는 부르지 않는다.
    public func noteOwned(tierID: String, tierName: String, justNow: Bool) {
        guard justNow else { return }
        let key = "tier." + tierID
        guard !upgradedThisRun.contains(key) else { return }
        upgradedThisRun.insert(key)
        show(.upgraded(tier: tierName))
    }

    /// 방금 팁을 보냈다. `LeeoTipJar` 가 새 팁을 셀 때 부른다.
    public func noteDonation() {
        show(.donated)
    }

    public func dismiss() { current = nil }
}

// MARK: - 화면

// 손목에는 띄우지 않는다.
#if !os(watchOS)
public extension View {
    /// 축하 · 감사를 이 화면 위에 띄운다. 앱의 루트(온보딩이 끝난 뒤 보이는 화면)에 한 번 붙인다.
    /// 화면에 쓰는 앱 이름은 번들의 현지화된 홈 화면 이름이다(지금 화면 언어). `appName` 은 그 이름이 없을 때만 쓴다 —
    /// 식별 이름(`Spec.appName`, 보통 한국어)을 넘겨도 영어 화면에 한국어 이름이 나오지 않는다.
    func leeoCelebrations(appName: String) -> some View {
        modifier(LeeoCelebrationHost(appName: appName))
    }
}

struct LeeoCelebrationHost: ViewModifier {
    let appName: String
    @ObservedObject private var center = LeeoCelebration.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                if let moment = center.current {
                    LeeoCelebrationView(moment: moment) { center.dismiss() }
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: center.current)
            // 개발자가 피드백 허브에서 쓴 공지가 있으면 가운데 카드로 한 번 (LeeoNotice).
            .modifier(LeeoNoticeHost())
            // 새 버전이 나왔으면 무엇이 좋아졌는지 아래쪽 카드로 한 번 (LeeoUpdate).
            .leeoUpdateBanner()
            // 무언가를 해낸 직후, 2주에 한 번 — 함께 쓰기 좋은 내 앱 하나 (LeeoCrossPromo).
            .modifier(LeeoCrossPromoHost())
            // 두 번째 실행부터, 본 적 없는 단축어가 있으면 Siri 에게 할 말을 아래쪽 카드로 한 번 (LeeoSiriIntro).
            .leeoSiriIntro(appName: appName)
    }
}

struct LeeoCelebrationView: View {
    let moment: LeeoCelebrationMoment
    let onClose: () -> Void
    @Environment(\.leeoStyle) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            if !reduceMotion {
                LeeoConfetti(accent: theme.accent)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            VStack(spacing: 14) {
                Image(systemName: moment.symbol)
                    .font(.system(size: 46, weight: .regular))
                    .foregroundStyle(theme.accent.gradient)
                    .symbolRenderingMode(.hierarchical)
                    .accessibilityHidden(true)
                Text(moment.title)
                    .font(.title.bold())
                    .foregroundStyle(theme.text)
                ForEach(Array(moment.lines.enumerated()), id: \.offset) { index, line in
                    Text(line)
                        .font(index == 0 ? .title3.weight(.semibold) : .body)
                        .foregroundStyle(index == 0 ? theme.text : theme.textMuted)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

                Button(action: onClose) {
                    Text(L("좋아요", comment: "Celebration: close button"))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous).fill(theme.accent))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(28)
            .frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: theme.radiusLg, style: .continuous).fill(theme.surface))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            .padding(24)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear {
            AccessibilityNotification.Announcement(([moment.title] + moment.lines).joined(separator: " ")).post()
            #if canImport(UIKit) && !os(visionOS)
            HapticManager.shared.success()
            #endif
        }
    }
}

// MARK: - 콘페티

/// 부드럽고 고급스러운 콘페티. 띄울 때마다 색 묶음 하나와 모양 섞임이 무작위로 정해진다 —
/// 샴페인 골드 · 파스텔 · 앱 색 톤 · 보석색. 리본 · 동그라미 · 둥근 조각 · 반짝임이 천천히 흔들리며 내리고,
/// 종이가 뒤집히듯 앞뒤로 돈다. 마지막 삼 할에서 서서히 사라진다.
struct LeeoConfetti: View {
    let accent: Color

    enum Shape: CaseIterable { case ribbon, disc, chip, sparkle }

    struct Particle {
        let x: Double, delay: Double, fall: Double, sway: Double, swaySpeed: Double
        let flip: Double, turn: Double, size: Double, color: Color, shape: Shape
    }

    static let duration = 4.8
    @State private var start = Date()
    @State private var particles: [Particle] = []

    /// 색 묶음 — 하나를 무작위로 고른다. 채도를 낮춰 들뜨지 않게.
    static func palettes(accent: Color) -> [[Color]] {
        [
            // 샴페인 골드
            [Color(red: 0.86, green: 0.72, blue: 0.45), Color(red: 0.95, green: 0.88, blue: 0.70),
             Color(red: 0.98, green: 0.96, blue: 0.90), Color(red: 0.80, green: 0.60, blue: 0.52)],
            // 파스텔
            [Color(red: 0.98, green: 0.78, blue: 0.82), Color(red: 0.80, green: 0.78, blue: 0.96),
             Color(red: 0.74, green: 0.91, blue: 0.86), Color(red: 0.99, green: 0.86, blue: 0.74), Color(red: 0.76, green: 0.87, blue: 0.98)],
            // 앱 색 톤
            [accent, accent.opacity(0.7), accent.opacity(0.45), .white.opacity(0.9), Color(red: 0.90, green: 0.78, blue: 0.52)],
            // 보석색
            [Color(red: 0.16, green: 0.50, blue: 0.42), Color(red: 0.20, green: 0.33, blue: 0.62),
             Color(red: 0.62, green: 0.20, blue: 0.32), Color(red: 0.86, green: 0.72, blue: 0.45)],
        ]
    }

    var body: some View {
        TimelineView(.animation(paused: Date().timeIntervalSince(start) > Self.duration + 0.5)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                let sparkle = context.resolve(Image(systemName: "sparkle"))
                for p in particles {
                    let life = (t - p.delay) / (Self.duration - p.delay)
                    guard life > 0, life < 1 else { continue }
                    // 처음엔 빠르게, 갈수록 천천히 — 공기에 받치듯.
                    let eased = 1 - pow(1 - life, 1.6)
                    var ctx = context
                    ctx.opacity = life > 0.7 ? (1 - life) / 0.3 : min(1, life * 6)
                    let y = -24 + eased * (size.height * 0.95 + 48) * p.fall
                    let x = p.x * size.width + sin(life * .pi * 2 * p.swaySpeed) * p.sway
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(life * p.turn))
                    // 앞뒤로 뒤집힌다 — 폭이 cos 로 줄었다 늘었다.
                    ctx.scaleBy(x: max(0.15, abs(cos(life * .pi * p.flip))), y: 1)
                    switch p.shape {
                    case .ribbon:
                        let rect = CGRect(x: -p.size * 0.18, y: -p.size, width: p.size * 0.36, height: p.size * 2)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: p.size * 0.18), with: .color(p.color))
                    case .disc:
                        ctx.fill(Path(ellipseIn: CGRect(x: -p.size / 2, y: -p.size / 2, width: p.size, height: p.size)), with: .color(p.color))
                    case .chip:
                        let rect = CGRect(x: -p.size / 2, y: -p.size * 0.3, width: p.size, height: p.size * 0.6)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: p.size * 0.15), with: .color(p.color))
                    case .sparkle:
                        ctx.scaleBy(x: p.size / 16, y: p.size / 16)
                        ctx.addFilter(.colorMultiply(p.color))
                        ctx.draw(sparkle, at: .zero)
                    }
                }
            }
        }
        .onAppear {
            start = Date()
            let palette = Self.palettes(accent: accent).randomElement()!
            // 모양 섞임도 매번 다르다 — 두세 가지를 골라 그 안에서 뿌린다.
            let shapes = Array(Shape.allCases.shuffled().prefix(Int.random(in: 2...3)))
            particles = (0..<Int.random(in: 60...80)).map { _ in
                Particle(x: .random(in: 0...1), delay: .random(in: 0...1.2),
                         fall: .random(in: 0.85...1.1), sway: .random(in: 14...42), swaySpeed: .random(in: 0.6...1.4),
                         flip: .random(in: 2...5), turn: .random(in: -4...4), size: .random(in: 6...11),
                         color: palette.randomElement()!, shape: shapes.randomElement()!)
            }
        }
    }
}
#endif
