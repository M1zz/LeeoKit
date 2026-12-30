import SwiftUI

// 카메라 기법 (v4.6)
//
// 영화가 카메라로 하는 일을 평소 화면의 크기 · 자리 · 흐림으로 옮긴 도구다. 3D 는 쓰지 않는다.
// 기법마다 노리는 것이 하나씩 있다 — 그 뜻에 맞는 순간에만 붙인다.
//
//   피사계 심도   .leeoDepth(시트가 떴는가)                새로 뜬 것이 앞, 원래 화면이 뒤
//   초점 이동     .leeoFocus(이 줄인가, active: 고르는 중)   지금 볼 것 하나만 남긴다
//   다가가기      .leeoPushInSource / .leeoPushIn           누른 카드가 그대로 상세 화면이 된다
//   옆으로 돌리기 .leeoPan(차례)                            같은 공간의 옆자리
//   스크롤 깊이   .leeoScrollDepth(느리기)                  먼 것은 느리게 지나간다
//   컷의 호흡     .leeoStagger(차례)                        중요한 것부터 드러난다
//   슬로 모션     Animation.leeoSlowFinish                 마지막 한 칸만 느리게
//   화면 밖 암시  .leeoPeek() · .leeoPeekItem()             가장자리에 걸친 다음 카드
//   물러나기      .leeoPullOut(trigger:)                    한 일을 전체 속에서 보여 주며 맺는다
//   조명 변화     .leeoWarmth(다 끝났는가)                  상태를 분위기로 먼저 알린다
//
// 한 화면에 하나만 쓴다. "움직임 줄이기" 를 켠 사람에게는 크기 · 자리는 움직이지 않고 밝기만 바뀐다.

public enum LeeoCamera {
    /// 카메라가 움직이는 박자. 천천히 떠나 빠르게 닿는다.
    public static let ease = Animation.timingCurve(0.3, 0, 0.1, 1, duration: 0.5)

    /// 컷의 호흡에서 몇 번째 것이 얼마나 늦게 들어오는가. 아홉 번째부터는 함께 들어온다(전체가 1초를 넘지 않게).
    public static func staggerDelay(order: Int) -> Double {
        Double(min(max(order, 0), 8)) * 0.07
    }

    /// 옆으로 돌릴 때 새 내용이 들어오는 쪽. 뒤 차례로 가면 오른쪽에서, 앞 차례로 가면 왼쪽에서 온다.
    /// 오른쪽에서 왼쪽으로 읽는 배치(아랍어 · 히브리어)에서는 뒤 차례가 왼쪽에 있으므로 반대다.
    public static func panOffset(from old: Int, to new: Int, rightToLeft: Bool = false) -> CGFloat {
        guard new != old else { return 0 }
        return (new > old) != rightToLeft ? 36 : -36
    }
}

public extension Animation {
    /// 슬로 모션: 빠르게 다가가 마지막 한 칸만 느리게 채운다. 진행 막대 · 목표 숫자가 끝에 닿는 순간에 쓴다.
    static var leeoSlowFinish: Animation { .timingCurve(0.05, 0.9, 0.1, 1, duration: 1.8) }
}

public extension View {
    /// 피사계 심도: 시트 · 입력창이 뜬 동안 뒤 화면이 살짝 작아지고 흐려지며 물러난다.
    func leeoDepth(_ isBehind: Bool) -> some View { modifier(LeeoDepthModifier(isBehind: isBehind)) }

    /// 초점 이동 · 시선 따라가기: 고르는 중(`active`)이면 그 줄(`isSubject`)만 선명하고 나머지는 흐려진다.
    func leeoFocus(_ isSubject: Bool, active: Bool) -> some View { modifier(LeeoFocusModifier(isSubject: isSubject, active: active)) }

    /// 다가가기의 출발점: 목록 · 격자의 카드에 붙인다. iOS 18 부터 움직이고, 그 아래와 다른 기기에서는 평소 전환이다.
    @ViewBuilder func leeoPushInSource(id: some Hashable, in namespace: Namespace.ID) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) { matchedTransitionSource(id: id, in: namespace) } else { self }
        #else
        self
        #endif
    }

    /// 다가가기의 도착점: 상세 화면(NavigationLink 의 목적지 · fullScreenCover 의 내용)에 붙인다.
    @ViewBuilder func leeoPushIn(id: some Hashable, in namespace: Namespace.ID) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) { navigationTransition(.zoom(sourceID: id, in: namespace)) } else { self }
        #else
        self
        #endif
    }

    /// 옆으로 돌리기: 기간 · 종류처럼 나란한 내용을 바꿀 때, 새 내용이 그 차례가 있는 쪽에서 들어온다.
    func leeoPan(_ index: Int) -> some View { modifier(LeeoPanModifier(index: index)) }

    /// 스크롤 깊이: 스크롤 안의 큰 제목 · 그림에 붙이면 내용보다 느리게 올라간다. `rate` 가 작을수록 멀리 있는 것.
    func leeoScrollDepth(_ rate: CGFloat = 0.5) -> some View { modifier(LeeoScrollDepthModifier(rate: rate)) }

    /// 컷의 호흡: 화면이 열릴 때 `order` 순서대로 조금씩 늦게 들어온다. 제목 0, 핵심 숫자 1, 나머지 2… 로 준다.
    func leeoStagger(_ order: Int) -> some View { modifier(LeeoStaggerModifier(order: order)) }

    /// 화면 밖 암시: 옆으로 넘기는 ScrollView 에 붙인다. 다음 카드가 가장자리에 걸쳐 보이고 카드마다 멈춘다.
    /// 안쪽 스택에 `.scrollTargetLayout()` 을 함께 붙인다.
    func leeoPeek(_ inset: CGFloat = 32) -> some View {
        contentMargins(.horizontal, inset, for: .scrollContent).scrollTargetBehavior(.viewAligned)
    }

    /// 화면 밖 암시의 카드: 가운데에서 벗어난 카드는 살짝 작고 옅어진다.
    func leeoPeekItem() -> some View { modifier(LeeoPeekItemModifier()) }

    /// 물러나기: 일을 하나 끝냈을 때(`trigger` 가 바뀔 때) 목록 전체가 가까이에서 제자리로 물러난다.
    func leeoPullOut(trigger: some Equatable) -> some View { modifier(LeeoPullOutModifier(trigger: trigger)) }

    /// 조명 변화: 다 끝낸 상태가 되면 화면에 따뜻한 빛이 천천히 든다.
    func leeoWarmth(_ isWarm: Bool) -> some View { modifier(LeeoWarmthModifier(isWarm: isWarm)) }
}

private struct LeeoDepthModifier: ViewModifier {
    let isBehind: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isBehind && !reduceMotion ? 0.94 : 1)
            .blur(radius: isBehind && !reduceMotion ? 3 : 0)
            .overlay { Color.black.opacity(isBehind ? 0.12 : 0).ignoresSafeArea().allowsHitTesting(false) }
            .animation(LeeoCamera.ease, value: isBehind)
    }
}

private struct LeeoFocusModifier: ViewModifier {
    let isSubject: Bool
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let away = active && !isSubject
        let near = active && isSubject
        content
            .scaleEffect(reduceMotion ? 1 : (near ? 1.03 : (away ? 0.97 : 1)))
            .blur(radius: away && !reduceMotion ? 4 : 0)
            .opacity(away ? 0.45 : 1)
            .shadow(color: .black.opacity(near ? 0.16 : 0), radius: near ? 14 : 0, y: near ? 8 : 0)
            .animation(LeeoCamera.ease, value: active)
            .animation(LeeoCamera.ease, value: isSubject)
    }
}

private struct LeeoPanModifier: ViewModifier {
    let index: Int
    @State private var shift: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var direction

    func body(content: Content) -> some View {
        content
            .offset(x: shift)
            .opacity(shift == 0 ? 1 : 0)
            .onChange(of: index) { old, new in
                guard !reduceMotion else { return }
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { shift = LeeoCamera.panOffset(from: old, to: new, rightToLeft: direction == .rightToLeft) }
                Task { @MainActor in withAnimation(LeeoCamera.ease) { shift = 0 } }
            }
    }
}

private struct LeeoScrollDepthModifier: ViewModifier {
    let rate: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let slow = reduceMotion ? 0 : 1 - min(max(rate, 0), 1)
        content.visualEffect { view, proxy in
            // 위로 올라간 만큼만 따라가 늦춘다. 아래로 당길 때는 그대로 둔다.
            view.offset(y: max(0, -proxy.frame(in: .scrollView).minY) * slow)
        }
    }
}

private struct LeeoStaggerModifier: ViewModifier {
    let order: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(LeeoCamera.ease.delay(LeeoCamera.staggerDelay(order: order))) { shown = true }
            }
    }
}

private struct LeeoPeekItemModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let still = reduceMotion
        content.scrollTransition(.interactive, axis: .horizontal) { view, phase in
            view.scaleEffect(phase.isIdentity || still ? 1 : 0.94).opacity(phase.isIdentity ? 1 : 0.7)
        }
    }
}

private struct LeeoPullOutModifier<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    @State private var scale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { scale = 1.035 }
                Task { @MainActor in withAnimation(.timingCurve(0.3, 0, 0.1, 1, duration: 0.7)) { scale = 1 } }
            }
    }
}

private struct LeeoWarmthModifier: ViewModifier {
    let isWarm: Bool

    func body(content: Content) -> some View {
        content.overlay {
            ZStack {
                Color.orange.opacity(0.07)
                RadialGradient(colors: [Color(red: 1, green: 0.72, blue: 0.36).opacity(0.3), .clear], center: .top, startRadius: 0, endRadius: 420)
            }
            .opacity(isWarm ? 1 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .animation(.easeInOut(duration: 1.2), value: isWarm)
        }
    }
}
