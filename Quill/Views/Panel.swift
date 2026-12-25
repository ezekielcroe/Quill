import SwiftUI

/// A titled group of rows, for screens that place several side by side. It
/// looks like a section of a form.
struct Panel<Accessory: View, Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let accessory: Accessory

    init(_ title: String, @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.title = title
        self.content = content()
        self.accessory = accessory()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline).foregroundStyle(Self.titleStyle).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            .frame(minHeight: 32)
            .padding(.horizontal, 16)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        if row.id != rows.last?.id { Divider().padding(.horizontal, 16) }
                    }
                }
            }
            .background(.panel, in: .rect(cornerRadius: Self.cornerRadius))
        }
    }

    #if os(iOS)
    private static var cornerRadius: CGFloat { 20 }
    private static var titleStyle: HierarchicalShapeStyle { .secondary }
    #else
    private static var cornerRadius: CGFloat { 8 }
    private static var titleStyle: HierarchicalShapeStyle { .primary }
    #endif
}

extension ShapeStyle where Self == Color {
    /// The fill of a form's section, and the page behind it.
    #if os(iOS)
    static var panel: Color { Color(.secondarySystemGroupedBackground) }
    static var page: Color { Color(.systemGroupedBackground) }
    #else
    static var panel: Color { Color(.quaternarySystemFill) }
    static var page: Color { Color(.windowBackgroundColor) }
    #endif
}

// MARK: - Placing the Table's panels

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
/// iPad moves the panels without starting them again.
struct TableColumns: Layout {
    let hasStats: Bool
    /// The narrowest a column can be before there is one fewer.
    let narrowest: CGFloat
    var spacing: CGFloat = 24

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = Self.usable(proposal.width)
        let frames = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: frames.compactMap { $0?.maxY }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            guard let frame else { continue }
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private static func usable(_ width: CGFloat?) -> CGFloat {
        guard let width, width.isFinite else { return 360 }
        return max(width, 0)
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect?] {
        let fitting = max(Int((width + spacing) / (narrowest + spacing)), 1)
        let columns = TablePanel.columns(fitting, hasStats: hasStats)
        let columnWidth = max((width - spacing * CGFloat(columns.count - 1)) / CGFloat(columns.count), 0)
        var frames = [CGRect?](repeating: nil, count: subviews.count)
        for (index, column) in columns.enumerated() {
            var y: CGFloat = 0
            for panel in column {
                guard let place = subviews.firstIndex(where: { $0[TablePanelKey.self] == panel }) else { continue }
                let height = subviews[place].sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
                frames[place] = CGRect(x: CGFloat(index) * (columnWidth + spacing), y: y, width: columnWidth, height: height)
                y += height + spacing
            }
        }
        return frames
    }
}
