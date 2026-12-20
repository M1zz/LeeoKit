//
//  LeeoTouchEffects.swift
//  LeeoKit
//
//  손으로 만지는 효과.
//
//      photo.leeoMistedGlass()                       // 김 서린 유리 — 문지르면 닦이고, 잠시 뒤 다시 서린다
//      prize.leeoScratchOff { reveal() }             // 은박 — 긁으면 벗겨지고, 반쯤 긁으면 다 걷힌다
//      Text("NEW").leeoShine()                       // 빛줄기 한 줄이 가끔 훑고 지나간다
//      sticker.leeoPeel(progress: peel)              // 모서리부터 말려 올라가며 떼어진다
//
//  - 김 서림은 누름을 가로채지 않는다(뒤 화면의 단추가 그대로 눌린다). 은박은 다 걷힐 때까지 뒤 화면을 막는다.
//  - 은박은 VoiceOver 에서 두 번 두드리면 걷힌다. 무엇이 가려져 있는지는 앱이 `.accessibilityLabel` 로 알려 준다.
//  - 셰이더가 없는 빌드에서는 김 서림 · 은박이 단색 막으로 그려지고, 빛 훑기는 꺼지고, 떼어 내기는 흐려지며 사라진다.
//

import SwiftUI

#if !os(watchOS)

public extension View {
    /// 유리에 김이 서린다. 손가락(마우스)으로 문지른 자리만 맑아지고, 잠시 뒤 다시 서린다.
    /// - Parameters:
    ///   - level: 세기. 셀수록 더 뿌옇다.
    ///   - clearsFor: 닦인 자리가 맑게 남는 시간(초). 그 뒤 서서히 다시 서린다.
    func leeoMistedGlass(_ active: Bool = true, level: LeeoEffectLevel = .regular, clearsFor: Double = 5) -> some View {
        modifier(LeeoMistedGlass(active: active, level: level, clearsFor: clearsFor))
    }

    /// 은박으로 덮는다. 긁으면 벗겨지고, 반쯤 긁으면 남은 은박이 걷히며 `onReveal` 이 한 번 불린다.
    func leeoScratchOff(_ active: Bool = true, onReveal: (() -> Void)? = nil) -> some View {
        modifier(LeeoScratchOff(active: active, onReveal: onReveal))
    }

    /// 빛줄기 한 줄이 `every` 초마다 훑고 지나간다. 그려진 자리에만 비친다 — 글자 · 배지 · 단추에.
    func leeoShine(_ active: Bool = true, every: Double = 3.5) -> some View {
        modifier(LeeoShine(active: active, every: max(every, 1.2)))
    }

    /// 스티커처럼 한 모서리부터 말려 올라가며 떼어진다. `progress` 를 0 에서 1 로 움직인다(`withAnimation` 으로).
    /// - Parameter corner: 떼기 시작하는 모서리.
    func leeoPeel(progress: Double, from corner: UnitPoint = .bottomTrailing) -> some View {
        modifier(LeeoPeel(progress: min(max(progress, 0), 1), corner: corner))
    }
}

// MARK: - 문지른 자국

/// 한 번 문지른 줄.
struct LeeoRubStroke {
    var points: [CGPoint] = []
    var times: [Date] = []
}

/// 문지른 자국을 뺀 가림막. 흰 자리에 막이 남는다.
/// `fadesAfter` 를 주면 그 시간이 지난 자국부터 서서히 메워진다.
struct LeeoRubMask: View {
    let strokes: [LeeoRubStroke]
    let width: CGFloat
    let softness: CGFloat
    var fadesAfter: Double? = nil
    var now = Date()

    static let fadeTime = 2.5

    var body: some View {
        Canvas { context, size in
            context.addFilter(.blur(radius: softness))
            context.fill(Path(CGRect(origin: .zero, size: size).insetBy(dx: -softness * 4, dy: -softness * 4)), with: .color(.white))
            context.blendMode = .destinationOut
            let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
            for stroke in strokes {
                guard let first = stroke.points.first else { continue }
                guard let fadesAfter else {
                    var path = Path()
                    path.move(to: first)
                    for point in stroke.points.dropFirst() { path.addLine(to: point) }
                    if stroke.points.count == 1 { path.addLine(to: first) }
                    context.stroke(path, with: .color(.white), style: style)
                    continue
                }
                // 오래된 마디부터 메워지게 마디마다 따로 긋는다.
                for index in stroke.points.indices {
                    let age = now.timeIntervalSince(stroke.times[index])
                    let alpha = 1 - min(max((age - fadesAfter) / Self.fadeTime, 0), 1)
                    guard alpha > 0 else { continue }
                    var path = Path()
                    path.move(to: stroke.points[max(index - 1, 0)])
                    path.addLine(to: stroke.points[index])
                    context.stroke(path, with: .color(.white.opacity(alpha)), style: style)
                }
            }
        }
    }
}

// MARK: - 김 서림

struct LeeoMistedGlass: ViewModifier {
    let active: Bool
    let level: LeeoEffectLevel
    let clearsFor: Double
    @State private var strokes: [LeeoRubStroke] = []
    @State private var rubbing = false

    func body(content: Content) -> some View {
        if active {
            content
                .overlay {
                    // 서린 유리 너머 — 뭉개진 뒤 화면에 뿌연 막. 문지른 자리만 걷어 낸다.
                    content
                        .blur(radius: level.scaled(5, 14))
                        .overlay { mist }
                        .mask { mask }
                        .clipped()
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .simultaneousGesture(rub)
        } else {
            content
        }
    }

    @ViewBuilder private var mist: some View {
        if LeeoShader.isAvailable {
            GeometryReader { geo in
                Rectangle().colorEffect(LeeoShader.make("leeoMist", [.float2(geo.size), .float(0), .float(level.value)]))
            }
        } else {
            Color.white.opacity(level.scaled(0.3, 0.6))
        }
    }

    private var mask: some View {
        // 닦은 자국이 있는 동안에만 시간을 흘려, 다시 서리는 것을 그린다.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: strokes.isEmpty)) { context in
            LeeoRubMask(strokes: strokes, width: 46, softness: 7, fadesAfter: clearsFor, now: context.date)
        }
    }

    private var rub: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let now = Date()
                if !rubbing {
                    rubbing = true
                    // 다 메워진 옛 자국은 버린다.
                    let limit = clearsFor + LeeoRubMask.fadeTime
                    strokes.removeAll { now.timeIntervalSince($0.times.last ?? now) > limit }
                    strokes.append(LeeoRubStroke())
                }
                strokes[strokes.count - 1].points.append(value.location)
                strokes[strokes.count - 1].times.append(now)
            }
            .onEnded { _ in rubbing = false }
    }
}

// MARK: - 은박

struct LeeoScratchOff: ViewModifier {
    let active: Bool
    let onReveal: (() -> Void)?
    @State private var strokes: [LeeoRubStroke] = []
    @State private var rubbing = false
    /// 긁힌 칸. 틀을 가로 12 · 세로 8 칸으로 나눠 센다.
    @State private var scratched: Set<Int> = []
    @State private var revealed = false

    private static let columns = 12
    private static let rows = 8

    func body(content: Content) -> some View {
        content.overlay {
            if active, !revealed {
                GeometryReader { geo in
                    coating
                        .mask { LeeoRubMask(strokes: strokes, width: 34, softness: 1.5) }
                        .contentShape(Rectangle())
                        .gesture(scratch(in: geo.size))
                }
                .transition(.opacity)
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { reveal() }
            }
        }
    }

    @ViewBuilder private var coating: some View {
        if LeeoShader.isAvailable {
            LeeoTiltClock { time, lean in
                GeometryReader { geo in
                    Rectangle().colorEffect(LeeoShader.make("leeoSilver", [.float2(geo.size), .float(time), .float(1),
                                                                         .float2(lean.width, lean.height)]))
                }
            }
        } else {
            LinearGradient(colors: [Color(white: 0.72), Color(white: 0.55), Color(white: 0.68)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func scratch(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if !rubbing {
                    rubbing = true
                    strokes.append(LeeoRubStroke())
                }
                strokes[strokes.count - 1].points.append(value.location)
                guard size.width > 0, size.height > 0 else { return }
                let column = min(max(Int(value.location.x / size.width * CGFloat(Self.columns)), 0), Self.columns - 1)
                let row = min(max(Int(value.location.y / size.height * CGFloat(Self.rows)), 0), Self.rows - 1)
                scratched.insert(row * Self.columns + column)
                if scratched.count * 2 >= Self.columns * Self.rows { reveal() }
            }
            .onEnded { _ in rubbing = false }
    }

    private func reveal() {
        guard !revealed else { return }
        withAnimation(.easeOut(duration: 0.5)) { revealed = true }
        #if canImport(UIKit) && !os(visionOS)
        HapticManager.shared.success()
        #endif
        onReveal?()
    }
}

// MARK: - 빛 훑기

struct LeeoShine: ViewModifier {
    let active: Bool
    let every: Double
    /// 한 번 훑는 데 걸리는 시간(초).
    private static let sweep = 0.9

    func body(content: Content) -> some View {
        if active, LeeoShader.isAvailable {
            // 동작 줄이기에서는 빛줄기가 없는 순간에 멈춘다.
            LeeoEffectClock(stillAt: Self.sweep * 1.1) { time in
                let progress = Double(time).truncatingRemainder(dividingBy: every) / Self.sweep
                content.visualEffect { view, proxy in
                    view.colorEffect(LeeoShader.make("leeoShine", [.float2(proxy.size), .float(progress)]))
                }
            }
        } else {
            content
        }
    }
}

// MARK: - 떼어 내기

struct LeeoPeel: ViewModifier, Animatable {
    var progress: Double
    let corner: UnitPoint

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        if LeeoShader.isAvailable {
            content.visualEffect { view, proxy in
                view.layerEffect(LeeoShader.make("leeoPeel", [.float2(proxy.size), .float(progress),
                                                             .float2(corner.x, corner.y)]),
                                 maxSampleOffset: proxy.size)
            }
        } else {
            content.opacity(1 - progress)
        }
    }
}
#endif
