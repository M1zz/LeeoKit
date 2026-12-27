//
//  LeeoChoice.swift
//  LeeoKit
//
//  설문의 보기 하나와, 보기를 고르는 칸.
//
//  글로만 묻던 한 문장 의견은 본 사람의 7% 만 답했고, 고르기가 앞에 있는 인터뷰 설문은 절반이 답했다
//  (2026-12-27). 그래서 누르는 것을 먼저 두고 글은 덧붙이고 싶은 사람만 쓴다. 글 칸을 없애지는 않는다 —
//  "밀어서 지우면 꺼진다" 같은 말은 보기로 받을 수 없다.
//

import Foundation

public struct LeeoChoice: Identifiable, Equatable, Sendable {
    /// 허브가 `고른 것:` 줄로 읽어 센다 — 한 번 정하면 바꾸지 않고, 번역하지 않는다.
    public let id: String
    /// 화면에 보이는 말. 앱이 정하는 보기면 앱의 번역으로 넘긴다.
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }

    /// 허브로 가는 글 — 고른 말 다음 줄에 덧붙인 글. 둘 중 하나만 있어도 된다.
    static func message(_ choice: String?, text: String) -> String {
        [choice ?? "", text.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

#if !os(watchOS)
import SwiftUI

/// 보기 여럿 중 하나. 누르면 고르고, 다시 누르면 푼다.
struct LeeoChoiceList: View {
    let choices: [LeeoChoice]
    @Binding var selection: LeeoChoice?

    var body: some View {
        VStack(spacing: 8) {
            ForEach(choices) { choice in
                let isOn = selection == choice
                Button {
                    selection = isOn ? nil : choice
                } label: {
                    Text(choice.title)
                        .font(.body.weight(.semibold))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        // 고르면 글자색 · 바탕색을 뒤집는다 — 어느 앱 색에서도 대비가 가장 크다.
                        .foregroundStyle(isOn ? AnyShapeStyle(.background) : AnyShapeStyle(.primary))
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isOn ? Color.primary : Color.primary.opacity(0.06)))
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .animation(.snappy(duration: 0.2), value: selection)
    }
}
#endif
