//
//  LeeoStyle.swift
//  LeeoKit
//
//  LeeoKit 화면 컴포넌트의 외형 값. 앱의 디자인 시스템과 무관하게 시스템 색 기본값으로
//  동작하고, 앱 테마가 있으면 `.leeoStyle(_:)`로 한 번 주입해서 앱과 같은 룩을 만든다.
//
//  사용 예 (앱 쪽):
//      LeeoFeedbackView<MyAppSpec>()
//          .leeoStyle(LeeoStyle(accent: theme.accent, bg: theme.bg, ...))
//

import SwiftUI

public struct LeeoStyle {
    public var accent: Color
    public var bg: Color
    public var surface: Color
    public var surfaceAlt: Color
    public var text: Color
    public var textMuted: Color
    /// 꾸밈(화살표 · 구분 아이콘)에만 쓴다. 글자에 쓰면 대비가 모자란다(기본값 tertiaryLabel 은 흰 바탕에서 약 2.5:1).
    /// 읽어야 하는 글은 `textMuted` 로.
    public var textFaint: Color
    public var radiusSm: CGFloat
    public var radiusLg: CGFloat

    public init(
        accent: Color = .accentColor,
        bg: Color = .leeoSystemBackground,
        surface: Color = .leeoSecondaryBackground,
        surfaceAlt: Color = .leeoSecondaryBackground,
        text: Color = .primary,
        textMuted: Color = .secondary,
        textFaint: Color = .leeoTertiaryLabel,
        radiusSm: CGFloat = 10,
        radiusLg: CGFloat = 20
    ) {
        self.accent = accent
        self.bg = bg
        self.surface = surface
        self.surfaceAlt = surfaceAlt
        self.text = text
        self.textMuted = textMuted
        self.textFaint = textFaint
        self.radiusSm = radiusSm
        self.radiusLg = radiusLg
    }
}

private struct LeeoStyleKey: EnvironmentKey {
    static let defaultValue = LeeoStyle()
}

public extension EnvironmentValues {
    var leeoStyle: LeeoStyle {
        get { self[LeeoStyleKey.self] }
        set { self[LeeoStyleKey.self] = newValue }
    }
}

public extension View {
    /// LeeoKit 컴포넌트에 앱 테마 룩을 주입한다.
    func leeoStyle(_ style: LeeoStyle) -> some View {
        environment(\.leeoStyle, style)
    }
}

// MARK: - 크로스 플랫폼 시스템 색 (iOS/Catalyst ↔ macOS)

public extension Color {
    static var leeoSystemBackground: Color {
        #if canImport(UIKit) && !os(watchOS)
        Color(UIColor.systemBackground)
        #elseif os(watchOS)
        Color.black
        #else
        Color(NSColor.windowBackgroundColor)
        #endif
    }

    static var leeoSecondaryBackground: Color {
        #if canImport(UIKit) && !os(watchOS)
        Color(UIColor.secondarySystemBackground)
        #elseif os(watchOS)
        Color(white: 0.11)
        #else
        Color(NSColor.controlBackgroundColor)
        #endif
    }

    static var leeoTertiaryLabel: Color {
        #if canImport(UIKit) && !os(watchOS)
        Color(UIColor.tertiaryLabel)
        #elseif os(watchOS)
        Color.secondary.opacity(0.6)
        #else
        Color(NSColor.tertiaryLabelColor)
        #endif
    }
}

// MARK: - 화면 바탕 (visionOS 에서는 칠하지 않는다)

public extension View {
    /// 화면(창) 바탕을 칠한다. **Vision Pro 에서는 칠하지 않는다** — 창이 유리라, 색을 깔면
    /// 그 유리가 불투명한 검은 판이 된다(2026-12 이어생각 · 인생맛집에서 실제로 나간 일).
    /// 목록이면 `scrollContentBackground(.hidden)` 도 함께 한다. 카드 · 칸 같은 안쪽 면에는 쓰지 않는다.
    @ViewBuilder
    func leeoPageBackground(_ color: Color) -> some View {
        #if os(visionOS)
        self
        #else
        scrollContentBackground(.hidden).background(color)
        #endif
    }
}
