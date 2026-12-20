//
//  LeeoEffects.swift
//  LeeoKit
//
//  진짜 같은 효과 — 그림 파일 없이 셰이더(Resources/LeeoEffects.metal)로 그린다.
//
//      Text("핫딜").leeoFlames()                 // 위로 불이 붙는다
//      card.leeoHeatHaze(from: .bottom)          // 불 위 풍경이 아지랑이로 일렁인다
//      screen.leeoRainOnGlass(isRaining)         // 유리에 빗방울이 맺혀 흐른다
//      screen.leeoSnow(isSnowing)                // 눈이 내린다 — 날씨 · 하늘 · 물 · 꾸밈 효과가 같은 꼴로 붙는다
//
//  세기는 모두 같은 눈금 `LeeoEffectLevel` 로 고른다 — `.subtle`(은은하게) · `.regular` · `.strong` · `.intense`(가장 세게),
//  그 사이는 `LeeoEffectLevel(0.4)` 처럼 0...1 로.
//
//      Text("핫딜").leeoFlames(level: .subtle)
//
//  - 동작 줄이기를 켠 사람에게는 멈춘 한 장면으로 보이고, 화면을 흔드는 것(아지랑이 · 물결)과 번쩍이는 것(번개)은 꺼진다.
//  - 저전력 모드에서는 초당 30장으로 낮춰 그린다. 화면에 보이지 않으면 시스템이 그리기를 멈춘다.
//  - 셰이더가 없는 빌드(`swift build`)에서는 아무것도 덧그리지 않는다 — 원래 화면 그대로다.
//  - 뒤 화면을 바꾸는 효과(아지랑이 · 빗방울 · 성에 · 물결)는 SwiftUI 가 그린 화면에만 듣는다(지도 · 웹뷰 같은 UIKit 뷰는 그대로 남는다).
//

import SwiftUI

/// 효과의 세기. 은은한 쪽(0)에서 센 쪽(1)까지 한 줄로 이어진 눈금이다.
public struct LeeoEffectLevel: Sendable, Equatable {
    public let value: Double
    public init(_ value: Double) { self.value = min(max(value, 0), 1) }

    /// 알아채는 사람만 알아챈다. 늘 떠 있는 목록 · 배지에.
    public static let subtle = LeeoEffectLevel(0.2)
    /// 보통. 따로 고르지 않으면 이것.
    public static let regular = LeeoEffectLevel(0.5)
    /// 눈에 띈다. 하루에 몇 번 보는 자리에.
    public static let strong = LeeoEffectLevel(0.75)
    /// 화면의 주인공. 잠깐 보이는 전면 화면에만.
    public static let intense = LeeoEffectLevel(1)

    func scaled(_ low: Double, _ high: Double) -> Double { low + (high - low) * value }
}

#if !os(watchOS)

// MARK: - 불과 열

public extension View {
    /// 이 뷰의 위쪽 가장자리에서 불이 타오른다. 핫딜 배지 · 인기 표식에 쓴다.
    /// - Parameters:
    ///   - height: 보통 세기일 때의 불길 높이(pt). 세기에 따라 낮아지거나 높아진다.
    ///   - level: 세기. 은은하면 낮은 잔불, 세면 높이 치솟는다.
    func leeoFlames(_ active: Bool = true, height base: CGFloat = 40, level: LeeoEffectLevel = .regular) -> some View {
        let height = base * level.scaled(0.6, 1.4)
        return background(alignment: .top) {
            if active {
                LeeoFlame(level: level)
                    .frame(height: height)
                    // 뿌리는 뷰 뒤에 묻히고, 둥근 모서리 옆으로 잘린 밑동이 보이지 않게 아래를 흐린다
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.78), .init(color: .clear, location: 1)],
                                         startPoint: .top, endPoint: .bottom))
                    .offset(y: -height * 0.78)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// 뜨거운 공기에 이 뷰가 일렁인다. 불 위에 놓인 풍경(카드 · 사진)에 건다.
    /// - Parameters:
    ///   - source: 열이 나는 자리. 그 위쪽만 일렁인다.
    ///   - width: 열의 폭(pt). `nil` 이면 뷰 폭 전체.
    ///   - rise: 일렁임이 닿는 높이(pt). `nil` 이면 뷰 꼭대기까지.
    ///   - level: 세기. 은은하면 1pt 남짓, 가장 세면 8pt 까지 밀린다 — 글자 위에는 `.regular` 아래로.
    func leeoHeatHaze(_ active: Bool = true, from source: UnitPoint = .bottom,
                      width: CGFloat? = nil, rise: CGFloat? = nil, level: LeeoEffectLevel = .regular) -> some View {
        let v = level.value
        return modifier(LeeoHeatHaze(active: active, source: source, width: width, rise: rise,
                                     strength: 1 + 2 * v + 5 * v * v))
    }

    /// 종이가 타들어 가듯 사라진다. 지우기 · 끝난 딜에. `progress` 를 0 에서 1 로 움직인다(`withAnimation` 으로).
    func leeoBurnAway(progress: Double) -> some View {
        modifier(LeeoBurnAway(progress: min(max(progress, 0), 1)))
    }
}

/// 타오르는 불. 준 틀을 아래에서 위로 채운다. 바탕은 투명하다.
public struct LeeoFlame: View {
    var level: LeeoEffectLevel
    public init(level: LeeoEffectLevel = .regular) { self.level = level }
    public var body: some View {
        LeeoEffectLayer(name: "leeoFlame", stillAt: 2.4, amount: level.scaled(0.55, 1.35))
    }
}

/// 피어오르는 연기. 준 틀을 아래에서 위로 채운다. 바탕은 투명하다.
public struct LeeoSmoke: View {
    var level: LeeoEffectLevel
    public init(level: LeeoEffectLevel = .regular) { self.level = level }
    public var body: some View {
        LeeoEffectLayer(name: "leeoSmoke", stillAt: 4, amount: level.scaled(0.5, 1.5))
    }
}

// MARK: - 날씨와 하늘

public extension View {
    /// 비 오는 날의 유리창. 화면이 김 서린 듯 흐려지고, 맺힌 방울이 뒤 풍경을 담은 채 흘러내린다.
    /// - Parameter level: 세기. 은은하면 방울 몇 개가 맺힌 이슬비, 세면 김이 짙게 서리고 방울이 줄줄 흐르는 장대비.
    func leeoRainOnGlass(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        modifier(LeeoLayerEffect(active: active, name: "leeoRainOnGlass", stillAt: 3, amount: level.scaled(0.25, 0.95), reach: 64))
    }

    /// 눈이 내린다. 세면 함박눈.
    func leeoSnow(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoSnow", amount: level.scaled(0.15, 0.9), glow: false)
    }

    /// 가장자리부터 성에가 낀다. 세면 가운데까지 얼어 들어온다.
    func leeoFrost(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        modifier(LeeoLayerEffect(active: active, name: "leeoFrost", stillAt: 1, amount: level.scaled(0.3, 1.0), reach: 8))
    }

    /// 안개가 낮게 깔려 흐른다.
    func leeoFog(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoFog", amount: level.scaled(0.3, 1.0), glow: false)
    }

    /// 가끔 번개가 친다. 세면 자주 친다. 동작 줄이기를 켠 사람에게는 치지 않는다.
    func leeoLightning(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoLightning", amount: level.value, glow: true, hiddenWhenStill: true)
    }

    /// 왼쪽 위에서 햇살이 쏟아진다.
    func leeoSunbeams(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoSunbeams", amount: level.scaled(0.35, 1.1), glow: true)
    }

    /// 별이 깜박이고 가끔 별똥별이 지나간다. 어두운 바탕에.
    func leeoStars(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoStars", amount: level.value, glow: true)
    }

    /// 오로라가 일렁인다. 어두운 바탕에.
    func leeoAurora(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoAurora", amount: level.scaled(0.4, 1.3), glow: true)
    }
}

// MARK: - 물

public extension View {
    /// 수면에 빗방울이 떨어진 듯 동그란 물결이 번지며 이 뷰가 출렁인다.
    func leeoRipples(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        modifier(LeeoRipples(active: active, amount: level.scaled(0.3, 1.2)))
    }

    /// 물 아래처럼 빛 그물이 어른거린다.
    func leeoCaustics(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoCaustics", amount: level.scaled(0.3, 1.1), glow: true)
    }
}

// MARK: - 꾸밈

public extension View {
    /// 금빛 반짝이가 여기저기서 빛난다. 유료 · 축하 · 새로 나온 것에.
    func leeoSparkle(_ active: Bool = true, level: LeeoEffectLevel = .regular) -> some View {
        leeoOverlay(active, "leeoSparkle", amount: level.value, glow: true)
    }

    /// 홀로그램 포일 카드 — 세로 줄이 든 무지개 띠, 각도가 맞을 때 번쩍이는 글리터, 빛이 닿은 자리의 눈부심.
    /// 그려진 자리에만 입혀진다 — 카드 · 배지 · 아이콘에.
    /// - Parameter tilt: 카드를 기울인 정도(가로 · 세로 −1...1). 손가락 · 마우스 · 기기 기울기를 넣으면 그에 따라 빛이 흐른다.
    ///   `nil` 이면 아이폰 · 아이패드에서는 기기를 기울이는 대로 따르고, 그 밖에서는 저절로 천천히 흔들린다.
    func leeoFoil(_ active: Bool = true, level: LeeoEffectLevel = .regular, tilt: CGSize? = nil) -> some View {
        modifier(LeeoFoil(active: active, amount: level.scaled(0.4, 1.4), tilt: tilt))
    }
}

// MARK: - 안쪽

extension View {
    /// 뷰 위에 효과 한 겹을 덮는다. `glow` 는 빛을 더하는 효과(별 · 햇살)라 밝게 겹친다.
    func leeoOverlay(_ active: Bool, _ name: String, amount: Double, glow: Bool, hiddenWhenStill: Bool = false) -> some View {
        overlay {
            if active {
                LeeoEffectLayer(name: name, amount: amount, hiddenWhenStill: hiddenWhenStill)
                    .blendMode(glow ? .plusLighter : .normal)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// 준 틀을 효과 하나로 채우는 한 겹.
struct LeeoEffectLayer: View {
    let name: String
    var stillAt: Double = 2
    let amount: Double
    var hiddenWhenStill = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !(hiddenWhenStill && reduceMotion) {
            LeeoEffectClock(stillAt: stillAt) { time in
                GeometryReader { geo in
                    Rectangle()
                        .colorEffect(LeeoShader.make(name, [.float2(geo.size), .float(time), .float(amount)]))
                }
            }
        }
    }
}

/// 뒤 화면을 읽어 다시 그리는 효과(빗방울 · 성에).
struct LeeoLayerEffect: ViewModifier {
    let active: Bool
    let name: String
    let stillAt: Double
    let amount: Double
    let reach: CGFloat

    func body(content: Content) -> some View {
        if active, LeeoShader.isAvailable {
            LeeoEffectClock(stillAt: stillAt) { time in
                content.visualEffect { view, proxy in
                    view.layerEffect(LeeoShader.make(name, [.float2(proxy.size), .float(time), .float(amount)]),
                                     maxSampleOffset: CGSize(width: reach, height: reach))
                }
            }
        } else {
            content
        }
    }
}

struct LeeoHeatHaze: ViewModifier {
    let active: Bool
    let source: UnitPoint
    let width: CGFloat?
    let rise: CGFloat?
    let strength: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active, !reduceMotion, LeeoShader.isAvailable {
            LeeoEffectClock { time in
                content.visualEffect { view, proxy in
                    view.distortionEffect(LeeoShader.make("leeoHeatHaze", [
                        .float(time), .float(strength),
                        .float2(source.x * proxy.size.width, source.y * proxy.size.height),
                        .float((width ?? proxy.size.width) / 2),
                        .float(max(rise ?? source.y * proxy.size.height, 1))
                    ]), maxSampleOffset: CGSize(width: strength * 1.5, height: strength))
                }
            }
        } else {
            content
        }
    }
}

struct LeeoRipples: ViewModifier {
    let active: Bool
    let amount: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if active, !reduceMotion, LeeoShader.isAvailable {
            LeeoEffectClock { time in
                content.visualEffect { view, proxy in
                    view.distortionEffect(LeeoShader.make("leeoRipples", [.float2(proxy.size), .float(time), .float(amount)]),
                                          maxSampleOffset: CGSize(width: 40, height: 40))
                }
            }
        } else {
            content
        }
    }
}

struct LeeoFoil: ViewModifier {
    let active: Bool
    let amount: Double
    let tilt: CGSize?

    func body(content: Content) -> some View {
        if active, LeeoShader.isAvailable {
            // 기울기를 따로 받지 않으면 기기 기울기(없으면 느린 흔들림)를 따른다.
            LeeoTiltClock { time, held in
                let lean = tilt ?? held
                content.visualEffect { view, proxy in
                    view.colorEffect(LeeoShader.make("leeoFoil", [.float2(proxy.size), .float(time), .float(amount),
                                                                  .float2(lean.width, lean.height)]))
                }
            }
        } else {
            content
        }
    }
}

struct LeeoBurnAway: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        if LeeoShader.isAvailable {
            content.visualEffect { view, proxy in
                view.colorEffect(LeeoShader.make("leeoBurnAway", [.float2(proxy.size), .float(progress)]))
            }
        } else {
            // 셰이더가 없으면 그냥 흐려지며 사라진다
            content.opacity(1 - progress)
        }
    }
}

enum LeeoShader {
    /// Xcode 가 패키지의 `.metal` 을 엮어 둔 묶음. `swift build` 에는 없다.
    static let isAvailable = Bundle.module.url(forResource: "default", withExtension: "metallib") != nil

    static func make(_ name: String, _ arguments: [Shader.Argument]) -> Shader {
        Shader(function: ShaderFunction(library: .bundle(.module), name: name), arguments: arguments)
    }
}

/// 효과에 흐르는 시간(초)을 대 준다. 동작 줄이기에서는 `stillAt` 한 장면에 멈춘다.
struct LeeoEffectClock<Content: View>: View {
    var stillAt: Double = 0
    @ViewBuilder let content: (Float) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        if !LeeoShader.isAvailable {
            EmptyView()
        } else if reduceMotion {
            content(Float(stillAt))
        } else {
            let interval = ProcessInfo.processInfo.isLowPowerModeEnabled ? 1.0 / 30 : 1.0 / 60
            TimelineView(.animation(minimumInterval: interval)) { context in
                content(Float(context.date.timeIntervalSince(start)))
            }
        }
    }
}
#endif
