import SwiftUI

/// A titled group of rows, for screens that place several side by side.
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
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                accessory
            }
            .frame(minHeight: 32)
            .padding(.horizontal, 4)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row.panelRow()
                        if row.id != rows.last?.id { PanelDivider() }
                    }
                }
            }
            .card(padding: 0)
        }
    }
}

extension View {
    /// The room around one row of a card.
    func panelRow() -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

/// The line between two rows of a card.
struct PanelDivider: View {
    var body: some View { Divider().padding(.horizontal, 16) }
}
