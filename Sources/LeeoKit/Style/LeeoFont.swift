//
//  LeeoFont.swift
//  LeeoKit
//
//  **고정 크기 글자를 설정의 글자 크기에 맞춰 키운다.**
//
//  `.font(.system(size: 17, weight: .semibold))` 는 설정 ▸ 손쉬운 사용 ▸ 더 큰 텍스트를 따라가지 않는다 —
//  작은 글씨가 안 보이는 사람에게만 화면이 작게 남는다. 디자인이 정한 크기는 지키면서 따라가게 하려면:
//
//      Text("오늘").leeoFont(size: 17, weight: .semibold)
//
//  기본 크기(설정 '보통')에서는 지금과 똑같고, 글자를 키우면 그 크기에 가까운 글꼴 스타일만큼 함께 커진다.
//  기준 스타일은 크기로 고른다(17 → body, 34 → largeTitle …). 다르게 커지길 원하면 `relativeTo:` 로 정한다.
//  장식용 큰 숫자 · 아이콘처럼 커지면 화면이 깨지는 것은 고정 크기로 둔다.
//

import SwiftUI

public extension View {
    /// 설정의 글자 크기를 따라가는 고정 크기 글자. 기본 크기에서는 `.font(.system(size:weight:design:))` 와 같다.
    func leeoFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                  relativeTo style: Font.TextStyle? = nil) -> some View {
        modifier(LeeoScaledFont(size: size, weight: weight, design: design,
                                style: style ?? LeeoScaledFont.nearestStyle(to: size)))
    }
}

struct LeeoScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }

    /// iOS 기본 크기(설정 '보통')의 글꼴 스타일 중 이 크기에 가장 가까운 것.
    static func nearestStyle(to size: CGFloat) -> Font.TextStyle {
        let styles: [(CGFloat, Font.TextStyle)] = [
            (11, .caption2), (12, .caption), (13, .footnote), (15, .subheadline), (16, .callout),
            (17, .body), (20, .title3), (22, .title2), (28, .title), (34, .largeTitle),
        ]
        return styles.min { abs($0.0 - size) < abs($1.0 - size) }!.1
    }
}
