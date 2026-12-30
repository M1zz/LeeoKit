//
//  LeeoInteraction.swift
//  LeeoKit
//
//  손끝에서 느껴지는 작은 연출 아홉 가지. 모든 앱이 같은 손맛을 갖게 한 곳에 둔다.
//
//   1. 좋아요는 사진 위에서 크게 터진다          .leeoDoubleTapBurst { like() }  ·  .leeoBurst(trigger:)
//   2. 사진은 누른 자리에서 그대로 펼쳐진다      .leeoZoomSource(id:in:isOpen:)  +  .leeoZoomOverlay(item:in:)
//   3. 창이 뜨면 뒤는 어둡고 흐릿하게            LeeoScrim()  ·  .leeoDimmedBehind(isPresented)
//   4. 틀렸거나 주의가 필요하면 살짝 흔든다      .leeoShake(trigger:)
//   5. 숫자는 툭 바뀌지 않고 굴러서 바뀐다       .leeoRolling(value)
//   6. 불러오는 동안은 뼈대를 보여 준다          .leeoSkeleton(isLoading)  ·  LeeoSkeletonRows()
//   7. 끝까지 당기면 늘어났다가 부드럽게 돌아온다 .leeoRubberBand()
//   8. 누른 단추가 기다림을 보여 주고, 끝나면 체크가 된다   LeeoAsyncButton  ·  LeeoPhaseIcon
//   9. 불러온 것은 흐릿했다가 선명해진다         .leeoBlurIn(isReady)  ·  .transition(.leeoBlur)
//
//  동작 줄이기를 켠 사람에게는 움직임을 빼고 결과만 보여 준다(터짐 · 흔들림 · 늘어남 · 반짝임 없음).
//

import SwiftUI

// MARK: - 1. 크게 터지는 좋아요

public extension View {
    /// `trigger` 가 바뀔 때마다 이 화면 위에서 그림이 크게 터진다. `at` 은 터지는 자리(없으면 가운데).
    func leeoBurst(trigger: Int, at point: CGPoint? = nil, symbol: String = "heart.fill", color: Color = .red) -> some View {
        modifier(LeeoBurstModifier(trigger: trigger, point: point, symbol: symbol, color: color))
    }

    /// 두 번 누르면 누른 자리에서 터지고 `perform` 을 부른다(사진의 좋아요).
    func leeoDoubleTapBurst(symbol: String = "heart.fill", color: Color = .red, perform: @escaping () -> Void) -> some View {
        modifier(LeeoDoubleTapBurst(symbol: symbol, color: color, perform: perform))
    }
}

private struct LeeoDoubleTapBurst: ViewModifier {
    let symbol: String
    let color: Color
    let perform: () -> Void
    @State private var count = 0
    @State private var point: CGPoint?

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture(count: 2).onEnded { tap in
                point = tap.location
                count += 1
                perform()
            })
            .leeoBurst(trigger: count, at: point, symbol: symbol, color: color)
    }
}

private struct LeeoBurstModifier: ViewModifier {
    let trigger: Int
    let point: CGPoint?
    let symbol: String
    let color: Color
    @State private var bursts: [Burst] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Burst: Identifiable { let id: Int; let point: CGPoint? }

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    ForEach(bursts) { burst in
                        LeeoBurstView(symbol: symbol, color: color, size: min(geo.size.width, geo.size.height) * 0.36, still: reduceMotion)
                            .position(burst.point ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2))
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .leeoFeel(.impact, trigger: trigger)
            .onChange(of: trigger) { _, id in
                bursts.append(Burst(id: id, point: point))
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { bursts.removeAll { $0.id == id } }
            }
    }
}

private struct LeeoBurstView: View {
    let symbol: String
    let color: Color
    let size: CGFloat
    let still: Bool
    @State private var popped = false
    @State private var gone = false

    var body: some View {
        ZStack {
            // 사방으로 튀는 작은 조각
            if !still {
                ForEach(0..<10, id: \.self) { i in
                    let angle = Double(i) / 10 * 2 * .pi + 0.3
                    Image(systemName: symbol)
                        .font(.system(size: size * (i % 2 == 0 ? 0.16 : 0.11)))
                        .foregroundStyle(color.opacity(0.9))
                        .offset(x: cos(angle) * size * (popped ? 0.95 : 0.1), y: sin(angle) * size * (popped ? 0.95 : 0.1))
                        .opacity(gone ? 0 : 1)
                }
            }
            Image(systemName: symbol)
                .font(.system(size: size))
                .foregroundStyle(color)
                .scaleEffect(popped || still ? 1 : 0.2)
                .offset(y: gone && !still ? -size * 0.25 : 0)
                .opacity(gone ? 0 : 1)
        }
        .onAppear {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.5)) { popped = true }
            withAnimation(.easeIn(duration: 0.32).delay(0.55)) { gone = true }
        }
    }
}

// MARK: - 2. 누른 자리에서 펼쳐지는 사진

public extension View {
    /// 작은 그림(목록의 사진) 쪽. `isOpen` 은 이 그림이 지금 크게 펼쳐져 있는가.
    func leeoZoomSource<ID: Hashable>(id: ID, in namespace: Namespace.ID, isOpen: Bool) -> some View {
        ZStack {
            // 펼쳐져 있는 동안에도 자리는 그대로 지킨다.
            self.hidden()
            if !isOpen { self.matchedGeometryEffect(id: id, in: namespace) }
        }
    }

    /// 큰 그림 쪽 — 화면의 바깥(루트)에 붙인다. 고른 것이 누른 자리에서 펼쳐지고, 뒤는 어둡고 흐릿해진다.
    /// 뒤를 누르거나 아래로 끌어내리면 제자리로 돌아간다.
    func leeoZoomOverlay<Item: Identifiable, Big: View>(item: Binding<Item?>, in namespace: Namespace.ID,
                                                        @ViewBuilder content: @escaping (Item) -> Big) -> some View {
        modifier(LeeoZoomOverlay(item: item, namespace: namespace, big: content))
    }
}

private struct LeeoZoomOverlay<Item: Identifiable, Big: View>: ViewModifier {
    @Binding var item: Item?
    let namespace: Namespace.ID
    let big: (Item) -> Big
    @State private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let shown = item {
                        LeeoScrim()
                            .opacity(1 - min(0.7, abs(drag.height) / 400))
                            .onTapGesture(perform: close)
                            .transition(.opacity)
                        Group {
                            if reduceMotion {
                                big(shown).transition(.opacity)
                            } else {
                                big(shown).matchedGeometryEffect(id: shown.id, in: namespace)
                            }
                        }
                        .offset(drag)
                        .scaleEffect(1 - min(0.25, abs(drag.height) / 1200))
                        .gesture(DragGesture()
                            .onChanged { drag = $0.translation }
                            .onEnded { value in
                                if abs(value.translation.height) > 120 { close() }
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { drag = .zero }
                            })
                        .accessibilityAddTraits(.isModal)
                        .accessibilityAction(.escape, close)
                    }
                }
            }
            .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86), value: item?.id)
    }

    private func close() { item = nil }
}

// MARK: - 3. 창 뒤는 어둡고 흐릿하게

/// 창(카드 · 큰 사진) 뒤에 까는 막 — 어둡게 덮고 뒤를 흐린다. 화면을 다 덮는다.
public struct LeeoScrim: View {
    /// 다른 카드(`LeeoPromptMetrics`)와 같은 어둡기. 손목에도 있어야 해서 여기 둔다.
    static let standardDim = 0.35
    private let dim: Double

    /// - Parameter dim: 어둡게 덮는 정도. 정하지 않으면 다른 카드와 같다.
    public init(dim: Double? = nil) { self.dim = dim ?? LeeoScrim.standardDim }

    public var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .overlay(Color.black.opacity(dim))
            .ignoresSafeArea()
    }
}

public extension View {
    /// 이 화면 위에 창이 떠 있는 동안 화면을 어둡고 흐릿하게 물린다(막을 깔 수 없는 자리에서).
    func leeoDimmedBehind(_ presented: Bool) -> some View {
        self
            .blur(radius: presented ? 8 : 0)
            .overlay(Color.black.opacity(presented ? LeeoScrim.standardDim : 0).ignoresSafeArea().allowsHitTesting(false))
            .animation(.easeInOut(duration: 0.25), value: presented)
    }
}

// MARK: - 4. 살짝 흔들어 알린다

public extension View {
    /// `trigger` 가 바뀌면 좌우로 살짝 흔든다(틀린 입력 · 주의). `when` 이 false 인 변화에는 흔들지 않는다.
    func leeoShake<V: Equatable>(trigger: V, when: Bool = true) -> some View {
        modifier(LeeoShakeModifier(trigger: trigger, when: when))
    }
}

private struct LeeoShakeModifier<V: Equatable>: ViewModifier {
    let trigger: V
    let when: Bool
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .modifier(LeeoShakeEffect(animatableData: CGFloat(shakes)))
            .leeoFeel(.warning, trigger: shakes)
            .onChange(of: trigger) { _, _ in
                guard when else { return }
                if reduceMotion { shakes += 1 } else { withAnimation(.linear(duration: 0.42)) { shakes += 1 } }
            }
    }
}

struct LeeoShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    /// 흔들림의 가로 자리. 한 번(0→1)에 세 번 오가고, 갈수록 잦아들어 제자리에서 끝난다.
    static func offset(_ progress: CGFloat, travel: CGFloat = 9) -> CGFloat {
        let k = progress - progress.rounded(.down)
        return travel * sin(k * .pi * 6) * (1 - k)
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: Self.offset(animatableData), y: 0))
    }
}

// MARK: - 5. 굴러서 바뀌는 숫자

public extension View {
    /// 숫자가 든 글에 붙인다 — 값이 바뀌면 자리마다 굴러서 바뀐다.
    func leeoRolling<V: Equatable>(_ value: V) -> some View {
        self
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(.snappy(duration: 0.4), value: value)
    }
}

// MARK: - 6. 불러오는 동안의 뼈대

public extension View {
    /// 불러오는 동안 글 · 그림을 회색 뼈대로 바꾸고 빛이 지나가게 한다. 누를 수 없다.
    func leeoSkeleton(_ loading: Bool) -> some View {
        modifier(LeeoSkeletonModifier(loading: loading))
    }
}

private struct LeeoSkeletonModifier: ViewModifier {
    let loading: Bool
    @State private var phase: CGFloat = -1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .redacted(reason: loading ? .placeholder : [])
            .overlay {
                if loading, !reduceMotion {
                    GeometryReader { geo in
                        LinearGradient(colors: [.clear, .white.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.6)
                            .offset(x: phase * geo.size.width)
                    }
                    .mask(content.redacted(reason: .placeholder))
                    .allowsHitTesting(false)
                    .onAppear {
                        phase = -0.6
                        withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
                    }
                }
            }
            .allowsHitTesting(!loading)
            .animation(.easeOut(duration: 0.3), value: loading)
    }
}

/// 아직 무엇이 올지 모를 때 세우는 뼈대 줄 — 목록 자리에 놓는다.
public struct LeeoSkeletonRows: View {
    private let count: Int
    @Environment(\.leeoStyle) private var theme

    public init(count: Int = 4) { self.count = count }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<count, id: \.self) { i in
                VStack(alignment: .leading, spacing: 8) {
                    bar.frame(width: i % 2 == 0 ? 180 : 130, height: 16)
                    bar.frame(height: 12)
                    bar.frame(width: 220, height: 12)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .leeoSkeleton(true)
        .accessibilityHidden(true)
    }

    private var bar: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(theme.textMuted.opacity(0.25))
    }
}

// MARK: - 7. 늘어났다가 돌아온다

public extension View {
    /// 끌면 버티며 조금 따라오다가, 놓으면 부드럽게 제자리로 돌아온다. 스크롤이 아닌 화면 · 카드에 쓴다
    /// (스크롤 화면은 시스템이 이미 그렇게 움직인다).
    func leeoRubberBand(_ axis: Axis = .vertical, limit: CGFloat = 90) -> some View {
        modifier(LeeoRubberBand(axis: axis, limit: limit))
    }
}

enum LeeoRubber {
    /// 끈 거리 → 실제로 따라오는 거리. 멀리 끌수록 덜 따라오고 `limit` 을 넘지 않는다.
    static func stretch(_ distance: CGFloat, limit: CGFloat) -> CGFloat {
        let d = abs(distance)
        return (distance < 0 ? -1 : 1) * limit * (1 - 1 / (d * 0.55 / limit + 1))
    }
}

private struct LeeoRubberBand: ViewModifier {
    let axis: Axis
    let limit: CGFloat
    @State private var pull: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .offset(x: axis == .horizontal ? pull : 0, y: axis == .vertical ? pull : 0)
            .simultaneousGesture(DragGesture(minimumDistance: 12)
                .onChanged { value in
                    guard !reduceMotion else { return }
                    pull = LeeoRubber.stretch(axis == .vertical ? value.translation.height : value.translation.width, limit: limit)
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) { pull = 0 }
                })
    }
}

// MARK: - 8. 기다림과 끝을 보여 주는 단추

public enum LeeoButtonPhase: Equatable, Sendable {
    case idle, loading, done, failed
}

/// 단추 안의 그림 — 평소에는 제 그림, 기다릴 때는 도는 표시, 끝나면 체크.
public struct LeeoPhaseIcon: View {
    private let phase: LeeoButtonPhase
    private let idle: String?

    public init(_ phase: LeeoButtonPhase, idle: String? = nil) {
        self.phase = phase
        self.idle = idle
    }

    public var body: some View {
        ZStack {
            switch phase {
            case .loading:
                ProgressView().transition(.opacity.combined(with: .scale(scale: 0.6)))
            case .done:
                Image(systemName: "checkmark").fontWeight(.bold).transition(.opacity.combined(with: .scale(scale: 0.3)))
            case .idle, .failed:
                if let idle { Image(systemName: idle).transition(.opacity.combined(with: .scale(scale: 0.6))) }
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: phase)
    }
}

/// 누르면 그 자리에서 기다림을 보여 주고, 끝나면 체크가 되는 단추. 실패하면 살짝 흔들고 처음으로 돌아간다.
///
///     LeeoAsyncButton("저장", systemImage: "tray.and.arrow.down") { try await save() }
///
public struct LeeoAsyncButton: View {
    private let title: String
    private let systemImage: String?
    private let action: () async throws -> Void
    private let onDone: (() -> Void)?
    @State private var phase: LeeoButtonPhase = .idle
    @State private var failures = 0
    @Environment(\.leeoStyle) private var theme
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - action: 기다릴 일. 던지면 실패로 본다.
    ///   - onDone: 체크가 잠깐 보인 뒤에 부른다(화면을 닫는 일 등).
    public init(_ title: String, systemImage: String? = nil, action: @escaping () async throws -> Void, onDone: (() -> Void)? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
        self.onDone = onDone
    }

    public var body: some View {
        Button {
            guard phase == .idle else { return }
            phase = .loading
            Task { @MainActor in
                do {
                    try await action()
                    phase = .done
                    try? await Task.sleep(nanoseconds: 1_100_000_000)
                    onDone?()
                    phase = .idle
                } catch {
                    phase = .idle
                    failures += 1
                }
            }
        } label: {
            HStack(spacing: 8) {
                LeeoPhaseIcon(phase, idle: systemImage).tint(.white)
                Text(title).font(.body.weight(.semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: theme.radiusSm + 4, style: .continuous)
                .fill(phase == .done ? Color.green : theme.accent.opacity(isEnabled ? 1 : 0.4)))
            .animation(.easeInOut(duration: 0.25), value: phase)
        }
        .buttonStyle(.plain)
        .leeoShake(trigger: failures)
        .leeoFeel(.success, trigger: phase == .done ? 1 : 0, onlyWhenRising: true)
    }
}

// MARK: - 9. 흐릿했다가 선명하게

public extension View {
    /// 준비되기 전에는 흐릿하고 옅게, 준비되면 선명하게.
    func leeoBlurIn(_ ready: Bool) -> some View {
        self
            .blur(radius: ready ? 0 : 10)
            .opacity(ready ? 1 : 0.35)
            .animation(.easeOut(duration: 0.45), value: ready)
    }
}

private struct LeeoBlurFade: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.blur(radius: on ? 10 : 0).opacity(on ? 0 : 1)
    }
}

public extension AnyTransition {
    /// 흐릿하게 나타나 선명해지고, 흐려지며 사라진다 — 불러온 내용이 뼈대를 갈아 끼울 때.
    static var leeoBlur: AnyTransition {
        .modifier(active: LeeoBlurFade(on: true), identity: LeeoBlurFade(on: false))
    }
}

// MARK: - 손끝의 진동

enum LeeoFeelKind { case impact, warning, success }

extension View {
    /// 값이 바뀔 때 가볍게 진동한다. 비전에는 진동이 없다.
    @ViewBuilder func leeoFeel(_ kind: LeeoFeelKind, trigger: Int, onlyWhenRising: Bool = false) -> some View {
        #if os(visionOS)
        self
        #else
        let feedback: SensoryFeedback = kind == .impact ? .impact(weight: .medium) : kind == .warning ? .warning : .success
        sensoryFeedback(feedback, trigger: trigger) { old, new in !onlyWhenRising || new > old }
        #endif
    }
}
