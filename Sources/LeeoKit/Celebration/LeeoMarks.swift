//
//  LeeoMarks.swift
//  LeeoKit
//
//  축하 · 감사 · 응원 부탁 카드의 머리 그림. 기호 하나를 띄우지 않고 손으로 그린 듯 겹쳐 그린다 —
//  부드러운 빛 · 동그란 바탕 · 통통한 하트(또는 별) · 반짝 윤기 · 작은 반짝이 둘.
//

import SwiftUI

// MARK: - 모양

/// 통통한 하트.
struct LeeoHeartShape: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var path = Path()
        path.move(to: p(0.5, 0.94))
        path.addCurve(to: p(0.02, 0.36), control1: p(0.30, 0.80), control2: p(0.02, 0.60))
        path.addCurve(to: p(0.5, 0.20), control1: p(0.02, 0.06), control2: p(0.40, 0.02))
        path.addCurve(to: p(0.98, 0.36), control1: p(0.60, 0.02), control2: p(0.98, 0.06))
        path.addCurve(to: p(0.5, 0.94), control1: p(0.98, 0.60), control2: p(0.70, 0.80))
        path.closeSubpath()
        return path
    }
}

/// 뾰족한 끝이 `points` 개인 별. 반짝이(4)와 별(5)에 쓴다.
struct LeeoStarShape: Shape {
    var points: Int = 5
    /// 안쪽 꼭짓점의 반지름 비율. 작을수록 가늘다.
    var inner: CGFloat = 0.5

    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        let outer = min(r.width, r.height) / 2
        var path = Path()
        for i in 0..<(points * 2) {
            let radius = i.isMultiple(of: 2) ? outer : outer * inner
            let angle = -CGFloat.pi / 2 + CGFloat(i) * .pi / CGFloat(points)
            let pt = CGPoint(x: c.x + cos(angle) * radius, y: c.y + sin(angle) * radius)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - 머리 그림

/// 따뜻한 하트 그림. 응원 부탁 · 감사 카드의 머리.
struct LeeoHeartMark: View {
    var size: CGFloat = 64
    var body: some View { LeeoDrawnMark(kind: .heart, size: size) }
}

struct LeeoDrawnMark: View {
    enum Kind { case heart, star }
    let kind: Kind
    var size: CGFloat
    @Environment(\.colorScheme) private var scheme

    private var colors: (top: Color, bottom: Color, glow: Color, plate: Color, spark: Color, spark2: Color) {
        switch kind {
        case .heart:
            return (Color(red: 1.00, green: 0.62, blue: 0.72), Color(red: 0.96, green: 0.33, blue: 0.52),
                    Color(red: 1.00, green: 0.55, blue: 0.68), Color(red: 1.00, green: 0.84, blue: 0.86),
                    Color(red: 1.00, green: 0.80, blue: 0.36), Color(red: 0.72, green: 0.66, blue: 1.00))
        case .star:
            return (Color(red: 1.00, green: 0.88, blue: 0.45), Color(red: 1.00, green: 0.62, blue: 0.22),
                    Color(red: 1.00, green: 0.78, blue: 0.40), Color(red: 1.00, green: 0.93, blue: 0.78),
                    Color(red: 1.00, green: 0.56, blue: 0.70), Color(red: 0.55, green: 0.78, blue: 1.00))
        }
    }

    var body: some View {
        let c = colors
        ZStack {
            // 부드러운 빛
            Circle()
                .fill(RadialGradient(colors: [c.glow.opacity(scheme == .dark ? 0.45 : 0.35), .clear],
                                     center: .center, startRadius: 0, endRadius: size * 0.75))
                .frame(width: size * 1.5, height: size * 1.5)
            // 동그란 바탕
            Circle()
                .fill(LinearGradient(colors: [c.plate.opacity(scheme == .dark ? 0.30 : 0.95),
                                              c.plate.opacity(scheme == .dark ? 0.14 : 0.55)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(Circle().strokeBorder(.white.opacity(scheme == .dark ? 0.12 : 0.6), lineWidth: max(1, size * 0.02)))
                .frame(width: size, height: size)
            // 몸통
            figure
                .fill(LinearGradient(colors: [c.top, c.bottom], startPoint: .top, endPoint: .bottom))
                .overlay(figure.stroke(LinearGradient(colors: [c.top, c.bottom], startPoint: .top, endPoint: .bottom),
                                       style: StrokeStyle(lineWidth: size * 0.05, lineJoin: .round)))
                .frame(width: size * 0.56, height: size * 0.56)
                .shadow(color: c.bottom.opacity(0.35), radius: size * 0.06, y: size * 0.03)
            // 반짝 윤기
            Ellipse()
                .fill(.white.opacity(0.75))
                .frame(width: size * 0.13, height: size * 0.08)
                .rotationEffect(.degrees(-35))
                .offset(x: -size * 0.12, y: kind == .heart ? -size * 0.10 : -size * 0.04)
            // 작은 반짝이 둘
            LeeoStarShape(points: 4, inner: 0.38)
                .fill(c.spark)
                .frame(width: size * 0.2, height: size * 0.2)
                .offset(x: size * 0.36, y: -size * 0.34)
            LeeoStarShape(points: 4, inner: 0.38)
                .fill(c.spark2)
                .frame(width: size * 0.12, height: size * 0.12)
                .offset(x: -size * 0.40, y: size * 0.22)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var figure: AnyShape {
        kind == .heart ? AnyShape(LeeoHeartShape()) : AnyShape(LeeoStarShape(points: 5, inner: 0.52))
    }
}
