import SwiftUI

/// How a width divides into columns. An upright fold always falls between two
/// of them, so that nothing sits in the bend.
nonisolated struct ColumnPlan: Equatable {
    struct Column: Equatable {
        let x: CGFloat
        let width: CGFloat
    }

    let columns: [Column]

    /// - Parameter narrowest: What a column needs before there is one fewer.
    init(width: CGFloat, narrowest: CGFloat, spacing: CGFloat, most: Int = .max, fold: Fold? = nil) {
        if let fold, fold.isUpright, fold.strip.minX > narrowest / 2, width - fold.strip.maxX > narrowest / 2 {
            // The strip may be thinner than the usual gap between columns.
            let gap = max(fold.strip.width, spacing)
            let (left, right) = (fold.strip.midX - gap / 2, fold.strip.midX + gap / 2)
            // As many on one side as on the other, whichever has less room.
            let number = Self.number(in: min(left, width - right), narrowest: narrowest, spacing: spacing, most: max(most / 2, 1))
            columns = Self.columns(number, from: 0, to: left, spacing: spacing)
                + Self.columns(number, from: right, to: width, spacing: spacing)
        } else {
            let number = Self.number(in: width, narrowest: narrowest, spacing: spacing, most: most)
            columns = Self.columns(number, from: 0, to: width, spacing: spacing)
        }
    }

    private static func number(in width: CGFloat, narrowest: CGFloat, spacing: CGFloat, most: Int) -> Int {
        min(max(Int((width + spacing) / (narrowest + spacing)), 1), most)
    }

    private static func columns(_ number: Int, from start: CGFloat, to end: CGFloat, spacing: CGFloat) -> [Column] {
        let width = max(end - start, 0)
        let each = max((width - spacing * CGFloat(number - 1)) / CGFloat(number), 0)
        return (0..<number).map { Column(x: start + CGFloat($0) * (each + spacing), width: each) }
    }
}

/// Cards of different heights in as many columns as fit. Each goes to the
/// shortest column so far, which keeps them roughly in reading order.
struct CardColumns: Layout {
    let narrowest: CGFloat
    var spacing: CGFloat = 20
    var fold: Fold?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(width: proposal.usableWidth, subviews: subviews).size(forWidth: proposal.usableWidth)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.place(in: frames(width: bounds.width, subviews: subviews), from: bounds.origin)
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let columns = ColumnPlan(width: width, narrowest: narrowest, spacing: spacing, fold: fold).columns
        var bottoms = [CGFloat](repeating: 0, count: columns.count)
        return subviews.map { subview in
            let place = bottoms.indices.min { bottoms[$0] < bottoms[$1] } ?? 0
            let column = columns[place]
            let height = subview.height(forWidth: column.width)
            defer { bottoms[place] += height + spacing }
            return CGRect(x: column.x, y: bottoms[place], width: column.width, height: height)
        }
    }
}

// MARK: - Shared by the layouts that make columns

extension ProposedViewSize {
    /// A width to lay out in, even when none is offered yet.
    var usableWidth: CGFloat {
        guard let width, width.isFinite else { return 360 }
        return max(width, 0)
    }
}

extension [CGRect] {
    /// What columns of these frames take up together.
    func size(forWidth width: CGFloat) -> CGSize { CGSize(width: width, height: map(\.maxY).max() ?? 0) }
}

extension LayoutSubview {
    func height(forWidth width: CGFloat) -> CGFloat {
        sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }
}

extension LayoutSubviews {
    /// Puts each in its frame. Only the width is passed on, because an exact
    /// height would be shared out between a card's rows, and squeeze some.
    func place(in frames: [CGRect], from origin: CGPoint) {
        for (subview, frame) in zip(self, frames) {
            subview.place(at: CGPoint(x: origin.x + frame.minX, y: origin.y + frame.minY),
                          proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }
}
