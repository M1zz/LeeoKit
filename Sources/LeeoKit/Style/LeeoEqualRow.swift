//
//  LeeoEqualRow.swift
//  LeeoKit
//
//  고를 칸을 같은 폭으로 나란히 세운다. 한 칸이라도 글이 꺾이면 모두 위아래로 세운다.
//  글자를 줄이거나 낱말 가운데를 끊지 않고 긴 언어 · 큰 글자를 받는 방법이다.
//

import SwiftUI

struct LeeoEqualRow: Layout {
    var spacing: CGFloat = 8

    private func isRow(_ subviews: Subviews, width: CGFloat?) -> Bool {
        guard let width else { return true }
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return widest <= cellWidth(subviews, in: width)
    }

    private func cellWidth(_ subviews: Subviews, in width: CGFloat) -> CGFloat {
        (width - spacing * CGFloat(subviews.count - 1)) / CGFloat(max(subviews.count, 1))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let gaps = spacing * CGFloat(subviews.count - 1)
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? widest * CGFloat(subviews.count) + gaps
        if isRow(subviews, width: width) {
            let cell = ProposedViewSize(width: cellWidth(subviews, in: width), height: nil)
            return CGSize(width: width, height: subviews.map { $0.sizeThatFits(cell).height }.max() ?? 0)
        }
        let cell = ProposedViewSize(width: width, height: nil)
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(cell).height }.reduce(gaps, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if isRow(subviews, width: bounds.width) {
            let width = cellWidth(subviews, in: bounds.width)
            for (index, view) in subviews.enumerated() {
                view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (width + spacing), y: bounds.minY),
                           proposal: ProposedViewSize(width: width, height: bounds.height))
            }
        } else {
            var y = bounds.minY
            for view in subviews {
                let height = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
                view.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
                y += height + spacing
            }
        }
    }
}
