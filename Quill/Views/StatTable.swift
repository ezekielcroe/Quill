import SwiftData
import SwiftUI

/// A player's stats: a name, a value, and the columns the GM has switched on.
/// Every player's table has the same rows. Without a player it is only the
/// names, for choosing them before anyone has joined.
struct StatTable: View {
    let campaign: Campaign
    let player: Player?

    #if os(iOS)
    private static let shortestRow: CGFloat = 52
    #else
    private static let shortestRow: CGFloat = 32
    #endif
    @ScaledMetric private var textHeight: CGFloat = 32
    @ScaledMetric private var valueTextWidth: CGFloat = 52
    @ScaledMetric private var nameWidth: CGFloat = 96
    @ScaledMetric private var limitWidth: CGFloat = 52

    private var rowHeight: CGFloat { max(Self.shortestRow, textHeight) }
    /// The step buttons keep their size when the text grows.
    private var valueWidth: CGFloat { 2 * StepButton.width + 8 + valueTextWidth }

    var body: some View {
        let stats = campaign.orderedStats
        VStack(alignment: .leading, spacing: 0) {
            if !stats.isEmpty {
                let hasNotes = player != nil && campaign.statColumns.contains(.note)
                // The notes give way first, and large text can need more yet.
                ViewThatFits(in: .horizontal) {
                    table(of: stats, columns: campaign.statColumns)
                    if hasNotes { table(of: stats, columns: campaign.statColumns.subtracting(.note), hasNotesBelow: true) }
                    table(of: stats, columns: campaign.statColumns.subtracting(.note), hasNotesBelow: hasNotes, isTight: true)
                    ScrollView(.horizontal) { table(of: stats, columns: campaign.statColumns) }
                }
                Divider()
            }
            NewStatField(campaign: campaign, isFirst: stats.isEmpty).frame(minHeight: rowHeight)
        }
    }

    private func table(of stats: [Stat], columns: StatColumns, hasNotesBelow: Bool = false, isTight: Bool = false) -> some View {
        let nameWidth = isTight ? self.nameWidth * 0.84 : self.nameWidth
        let valueWidth = isTight ? self.valueWidth * 0.87 : self.valueWidth
        let limitWidth = isTight ? self.limitWidth * 0.7 : self.limitWidth
        return Grid(alignment: .leading, horizontalSpacing: isTight ? 4 : 8, verticalSpacing: 0) {
            if player != nil {
                GridRow {
                    Text("Stat")
                    Text("Value").gridColumnAlignment(.center)
                    ForEach(StatColumns.choices.filter { columns.contains($0.column) }, id: \.name) { Text($0.name) }
                    Color.clear.frame(width: 1, height: 1)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
                // Each cell already says which column it is in.
                .accessibilityHidden(true)
            }
            ForEach(stats) { stat in
                if player != nil || stat.id != stats.first?.id { Divider().gridCellUnsizedAxes(.horizontal) }
                GridRow {
                    StatNameCell(stat: stat).frame(minWidth: nameWidth, idealWidth: nameWidth, maxWidth: .infinity, alignment: .leading)
                    if let player {
                        StatValueField(stat: stat, player: player, isInTable: true)
                            .frame(minWidth: valueWidth, idealWidth: valueWidth, maxWidth: valueWidth * 1.4)
                        if columns.contains(.maximum) {
                            StatLimitCell(name: "Max", keyPath: \.maximum, stat: stat, player: player).frame(width: limitWidth)
                        }
                        if columns.contains(.minimum) {
                            StatLimitCell(name: "Min", keyPath: \.minimum, stat: stat, player: player).frame(width: limitWidth)
                        }
                        if columns.contains(.note) {
                            StatNoteCell(stat: stat, player: player).frame(minWidth: nameWidth, idealWidth: nameWidth, maxWidth: .infinity)
                        }
                    }
                    StatMenu(stat: stat, campaign: campaign, isFirst: stat.id == stats.first?.id, isLast: stat.id == stats.last?.id)
                }
                .frame(height: rowHeight)
                if hasNotesBelow, let player {
                    StatNoteCell(stat: stat, player: player)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 8)
                        .gridCellUnsizedAxes(.horizontal)
                }
            }
        }
        .textFieldStyle(.plain)
    }
}

/// Which optional columns the tables have.
struct StatColumnsMenu: View {
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Menu("Columns", systemImage: "tablecells") {
            ForEach(StatColumns.choices, id: \.name) { column, name in
                Toggle(name, isOn: Binding(get: { campaign.statColumns.contains(column) }, set: { isOn in
                    modelContext.performUndoable(isOn ? "Show \(name) Column" : "Hide \(name) Column") {
                        if isOn { campaign.statColumns.insert(column) } else { campaign.statColumns.remove(column) }
                    }
                }))
            }
        }
    }
}

// MARK: - Cells

private struct StatNameCell: View {
    let stat: Stat

    var body: some View {
        HStack(spacing: 4) {
            NameField(for: stat, \.name, kind: "Stat").labelsHidden().accessibilityLabel("Stat")
            if stat.isShared {
                Image(systemName: "eye")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Shown to players")
            }
        }
    }
}

/// A maximum or minimum. Empty means there is none.
private struct StatLimitCell: View {
    let name: String
    let keyPath: WritableKeyPath<StatLine, Int?>
    let stat: Stat
    let player: Player

    var body: some View {
        let limit = player.line(for: stat)[keyPath: keyPath]
        HeldField(text: limit.map { String($0) } ?? "", action: "Change \(stat.name) \(name)", tidy: StatLine.tidyLimit) { typed in
            var line = player.line(for: stat)
            line[keyPath: keyPath] = StatEntry.number(typed)
            player.setLine(line, for: stat)
        } field: {
            TextField("\(name) \(stat.name) for \(player.name)", text: $0, prompt: Text("–"))
                .labelsHidden()
                .accessibilityLabel("\(name) \(stat.name) for \(player.name)")
                .monospacedDigit()
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                #endif
        }
    }
}

private struct StatNoteCell: View {
    let stat: Stat
    let player: Player

    var body: some View {
        HeldField(text: player.line(for: stat).note, action: "Change \(stat.name) Note", tidy: { $0.trimmed }) { typed in
            var line = player.line(for: stat)
            line.note = typed
            player.setLine(line, for: stat)
        } field: {
            TextField("Note on \(stat.name) for \(player.name)", text: $0, prompt: Text("Add a note"))
                .labelsHidden()
                .accessibilityLabel("Note on \(stat.name) for \(player.name)")
        }
    }
}

private struct StatMenu: View {
    @Bindable var stat: Stat
    let campaign: Campaign
    let isFirst: Bool
    let isLast: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var isConfirming = false

    var body: some View {
        Menu("More for \(stat.name)", systemImage: "ellipsis.circle") {
            Toggle("Show to Players", systemImage: "eye", isOn: Binding(get: { stat.isShared }, set: { isShared in
                modelContext.performUndoable("Change Visibility") { stat.isShared = isShared }
            }))
            Button("Move Up", systemImage: "arrow.up") { move(by: -1) }.disabled(isFirst)
            Button("Move Down", systemImage: "arrow.down") { move(by: 1) }.disabled(isLast)
            Button("Delete Stat…", systemImage: "trash", role: .destructive) { isConfirming = true }
        }
        .rowMenu()
        .alert("Delete “\(stat.name)”?", isPresented: $isConfirming) {
            Button("Delete Stat", role: .destructive) {
                modelContext.performForGood { modelContext.delete(stat) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It goes from every player's table, along with what you filled in. You can't undo this.")
        }
    }

    private func move(by step: Int) {
        modelContext.performUndoable("Move Stat") { campaign.moveStat(stat, by: step) }
    }
}

/// The empty row at the end, which adds a stat to every player's table.
private struct NewStatField: View {
    let campaign: Campaign
    let isFirst: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @FocusState private var isNaming: Bool

    var body: some View {
        HStack {
            TextField("New stat", text: $name, prompt: Text(isFirst ? "New stat, such as HP" : "New stat"))
                .labelsHidden()
                .accessibilityLabel("New stat")
                .textFieldStyle(.plain)
                .focused($isNaming)
                .onSubmit(add)
            if !name.trimmed.isEmpty { Button("Add Stat", action: add).buttonStyle(.borderless) }
        }
    }

    /// Keeps the box ready for the next one.
    private func add() {
        guard !name.trimmed.isEmpty else { return }
        modelContext.performUndoable("Add Stat") { _ = campaign.addStat(named: name.trimmed) }
        name = ""
        isNaming = true
    }
}
