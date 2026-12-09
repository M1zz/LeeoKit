//
//  LeeoConfetti.swift
//  LeeoKit
//
//  축하 · 감사 카드 뒤에서 **팡팡 터지는** 콘페티. 띄울 때마다 다르다 —
//  색 묶음 하나(파스텔과 선명한 색을 섞은 것), 두세 번 시차를 둔 터짐, 터지는 자리 · 방향 · 세기 · 도는 속도,
//  모양 섞임(둥근 조각 · 동그라미 · 하트 · 별 · 반짝이 · 리본 · 꼬불 띠)이 모두 무작위다.
//
//  위로 튀어 올랐다가 공기에 받치듯 느려지고, 흔들리며 내려와 서서히 사라진다(선형 저항 + 중력, 닫힌 식이라 매 프레임 계산이 가볍다).
//  동작 줄이기를 켠 사람에게는 날아다니지 않고 제자리에서 반짝이다 사라진다.
//

import SwiftUI

#if !os(watchOS)
struct LeeoConfetti: View {
    let accent: Color
    var reduceMotion: Bool = false
    /// 미리 보기 · 스크린샷용 — 이 시각(초)의 한 장면을 멈춰 그린다.
    var frozenAt: Double? = nil

    enum Piece: CaseIterable { case chip, disc, heart, star, sparkle, ribbon, streamer }

    struct Particle {
        /// 터지는 자리 (화면 비율)
        let origin: CGPoint
        let delay: Double
        /// 처음 속도 (화면 짧은 변의 비율 / 초)
        let vx: Double, vy: Double
        let drag: Double
        let life: Double
        let spin: Double, flip: Double, wobble: Double, phase: Double
        let size: Double
        let color: Color
        let piece: Piece
    }

    static let duration = 4.6
    private static let gravity = 1.15

    @State private var start = Date()
    @State private var particles: [Particle]

    init(accent: Color, reduceMotion: Bool = false, frozenAt: Double? = nil) {
        self.accent = accent
        self.reduceMotion = reduceMotion
        self.frozenAt = frozenAt
        _particles = State(initialValue: reduceMotion ? Self.twinkles(accent: accent) : Self.bursts(accent: accent))
    }

    /// 색 묶음 — 하나를 무작위로 고른다. 파스텔에 선명한 색 한둘을 섞어 들뜨면서도 예쁘게.
    static func palettes(accent: Color) -> [[Color]] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        return [
            // 소르베 — 분홍 · 복숭아 · 민트 · 하늘 + 선명한 핑크
            [c(1.00, 0.71, 0.78), c(1.00, 0.82, 0.66), c(0.67, 0.92, 0.82), c(0.68, 0.84, 1.00), c(1.00, 0.36, 0.58), c(1.00, 0.85, 0.35)],
            // 캔디 — 선명한 원색을 조금 부드럽게
            [c(1.00, 0.42, 0.48), c(1.00, 0.74, 0.20), c(0.30, 0.82, 0.62), c(0.36, 0.60, 1.00), c(0.74, 0.50, 1.00), c(1.00, 0.60, 0.80)],
            // 라벤더 꿈 — 보라 · 분홍 · 하늘 · 금
            [c(0.80, 0.70, 1.00), c(1.00, 0.70, 0.86), c(0.66, 0.86, 1.00), c(1.00, 0.88, 0.55), c(0.58, 0.42, 0.95), c(1.00, 1.00, 1.00)],
            // 샴페인 — 금빛과 크림, 장밋빛 한 점
            [c(0.96, 0.80, 0.45), c(1.00, 0.92, 0.72), c(1.00, 0.97, 0.90), c(0.98, 0.62, 0.62), c(1.00, 0.72, 0.30)],
            // 앱 색 — 앱의 색을 중심으로 파스텔을 곁들인다
            [accent, accent.opacity(0.65), c(1.00, 0.78, 0.84), c(1.00, 0.88, 0.55), c(0.74, 0.90, 1.00), .white],
        ]
    }

    // MARK: 만들기

    /// 두세 번 시차를 둔 터짐.
    static func bursts(accent: Color) -> [Particle] {
        let palette = palettes(accent: accent).randomElement()!
        // 모양 섞임도 매번 다르다 — 넷에서 여섯 가지를 골라 그 안에서 뿌린다.
        let pieces = Array(Piece.allCases.shuffled().prefix(Int.random(in: 4...6)))
        let pops = Int.random(in: 2...3)
        var out: [Particle] = []
        for pop in 0..<pops {
            let origin = CGPoint(x: .random(in: 0.18...0.82), y: .random(in: 0.38...0.68))
            let delay = pop == 0 ? 0 : Double(pop) * .random(in: 0.32...0.5)
            // 가장자리에서 터지면 안쪽으로 기운다.
            let aim = -Double.pi / 2 + (0.5 - origin.x) * 1.1
            let spread = Double.random(in: 0.45...0.7) * .pi
            for _ in 0..<Int.random(in: 42...56) {
                let angle = aim + .random(in: -spread / 2...spread / 2)
                let speed = Double.random(in: 0.7...1.9)
                out.append(Particle(
                    origin: origin, delay: delay + .random(in: 0...0.06),
                    vx: cos(angle) * speed, vy: sin(angle) * speed,
                    drag: .random(in: 1.6...2.6), life: .random(in: 2.6...4.2),
                    spin: .random(in: -7...7), flip: .random(in: 1.5...5), wobble: .random(in: 0.006...0.03),
                    phase: .random(in: 0...(2 * .pi)), size: .random(in: 6...12),
                    color: palette.randomElement()!, piece: pieces.randomElement()!))
            }
        }
        return out
    }

    /// 동작 줄이기 — 제자리에서 반짝이는 작은 조각들.
    static func twinkles(accent: Color) -> [Particle] {
        let palette = palettes(accent: accent).randomElement()!
        return (0..<22).map { _ in
            Particle(origin: CGPoint(x: .random(in: 0.06...0.94), y: .random(in: 0.08...0.92)),
                     delay: .random(in: 0...0.8), vx: 0, vy: 0, drag: 1, life: .random(in: 2.2...3.4),
                     spin: 0, flip: 0, wobble: 0, phase: .random(in: 0...(2 * .pi)), size: .random(in: 6...11),
                     color: palette.randomElement()!, piece: [.sparkle, .heart, .disc, .star].randomElement()!)
        }
    }

    // MARK: 그리기

    var body: some View {
        if let frozenAt {
            Canvas { context, size in draw(&context, size: size, t: frozenAt) }
        } else {
            TimelineView(.animation(paused: Date().timeIntervalSince(start) > Self.duration + 0.5)) { timeline in
                Canvas { context, size in
                    draw(&context, size: size, t: timeline.date.timeIntervalSince(start))
                }
            }
            .onAppear { start = Date() }
        }
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, t: Double) {
        let unit = min(size.width, size.height)
        for p in particles {
            let age = t - p.delay
            guard age > 0, age < p.life else { continue }
            var ctx = context
            let progress = age / p.life
            if reduceMotion {
                // 천천히 나타났다 사라지며 반짝인다.
                ctx.opacity = sin(progress * .pi) * (0.55 + 0.45 * sin(age * 3 + p.phase))
                ctx.translateBy(x: p.origin.x * size.width, y: p.origin.y * size.height)
                ctx.scaleBy(x: 0.85 + 0.15 * sin(age * 2 + p.phase), y: 0.85 + 0.15 * sin(age * 2 + p.phase))
                drawPiece(&ctx, p, age: age)
                continue
            }
            // 선형 저항 + 중력의 닫힌 식.
            let k = p.drag, g = Self.gravity
            let e = (1 - exp(-k * age)) / k
            let x = p.origin.x * size.width + (p.vx * e + sin(age * 4 + p.phase) * p.wobble) * unit
            let y = p.origin.y * size.height + ((p.vy - g / k) * e + g / k * age) * unit
            // 터질 때 작게 튀어나와 커지고, 끝의 사 할에서 서서히 사라진다.
            ctx.opacity = progress > 0.6 ? max(0, (1 - progress) / 0.4) : 1
            let pop = min(1, 0.35 + age * 6)
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: .radians(age * p.spin + p.phase))
            ctx.scaleBy(x: pop * max(0.2, abs(cos(age * p.flip + p.phase))), y: pop)
            drawPiece(&ctx, p, age: age)
        }
    }

    private func drawPiece(_ ctx: inout GraphicsContext, _ p: Particle, age: Double) {
        let s = p.size
        let shading = GraphicsContext.Shading.color(p.color)
        switch p.piece {
        case .chip:
            ctx.fill(Path(roundedRect: CGRect(x: -s / 2, y: -s * 0.32, width: s, height: s * 0.64), cornerRadius: s * 0.18), with: shading)
        case .disc:
            ctx.fill(Path(ellipseIn: CGRect(x: -s / 2, y: -s / 2, width: s, height: s)), with: shading)
        case .heart:
            ctx.fill(LeeoHeartShape().path(in: CGRect(x: -s * 0.65, y: -s * 0.6, width: s * 1.3, height: s * 1.2)), with: shading)
        case .star:
            ctx.fill(LeeoStarShape(points: 5, inner: 0.5).path(in: CGRect(x: -s * 0.7, y: -s * 0.7, width: s * 1.4, height: s * 1.4)), with: shading)
        case .sparkle:
            ctx.fill(LeeoStarShape(points: 4, inner: 0.36).path(in: CGRect(x: -s * 0.8, y: -s * 0.8, width: s * 1.6, height: s * 1.6)), with: shading)
        case .ribbon:
            ctx.fill(Path(roundedRect: CGRect(x: -s * 0.17, y: -s, width: s * 0.34, height: s * 2), cornerRadius: s * 0.17), with: shading)
        case .streamer:
            // 꼬불꼬불한 띠 — 물결이 흐르듯 움직인다.
            var path = Path()
            let length = s * 3.2
            for i in 0...12 {
                let u = Double(i) / 12
                let pt = CGPoint(x: sin(u * .pi * 3 + age * 6) * s * 0.35, y: -length / 2 + u * length)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ctx.stroke(path, with: shading, style: StrokeStyle(lineWidth: s * 0.32, lineCap: .round, lineJoin: .round))
        }
    }
}
#endif
