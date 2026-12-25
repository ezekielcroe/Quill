import SwiftUI

/// The parts of the Table screen, in the order they are read when stacked.
enum TablePanel: CaseIterable {
    case today, session, ready, progress, stats, shared

    /// Which panels go in each column. A panel keeps its place whatever it
    /// holds, so nothing jumps to another column in the middle of a session.
    static func columns(_ number: Int, hasStats: Bool) -> [[TablePanel]] {
        switch (number, hasStats) {
        case (3..., true): [[.today, .ready, .shared], [.progress], [.session, .stats]]
        case (3..., false): [[.today, .ready], [.progress], [.session, .shared]]
        case (2, true): [[.today, .ready, .progress, .shared], [.session, .stats]]
        case (2, false): [[.today, .ready, .shared], [.session, .progress]]
        default: [allCases]
        }
    }
}

extension View {
    func tablePanel(_ panel: TablePanel) -> some View { layoutValue(key: TablePanelKey.self, value: panel) }
}

private nonisolated struct TablePanelKey: LayoutValueKey {
    static let defaultValue: TablePanel? = nil
}

/// Puts the panels in as many columns as fit. A layout, so that turning the
/// iPad or bending an iPhone Duo moves the panels without starting them again.
struct TableColumns: Layout {
    let hasStats: Bool
    /// The narrowest a column can be before there is one fewer.
    let narrowest: CGFloat
    var fold: Fold?

    private static let spacing: CGFloat = 24

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        frames(width: proposal.usableWidth, subviews: subviews).size(forWidth: proposal.usableWidth)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.place(in: frames(width: bounds.width, subviews: subviews), from: bounds.origin)
    }

    /// One for each view, in the order they were given.
    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        let places = ColumnPlan(width: width, narrowest: narrowest, spacing: Self.spacing, most: 3, fold: fold).columns
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        for (panels, column) in zip(TablePanel.columns(places.count, hasStats: hasStats), places) {
            var top: CGFloat = 0
            for panel in panels {
                // Without a calendar there is no card for today.
                guard let index = subviews.firstIndex(where: { $0[TablePanelKey.self] == panel }) else { continue }
                let height = subviews[index].height(forWidth: column.width)
                frames[index] = CGRect(x: column.x, y: top, width: column.width, height: height)
                top += height + Self.spacing
            }
        }
        return frames
    }
}
