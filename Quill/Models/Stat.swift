import Foundation
import SwiftData

/// Something the GM tracks for every player, such as hit points. A campaign
/// can have none.
@Model
final class Stat {
    var id: UUID = UUID()
    var name: String = ""
    var sortOrder: Int = 0
    /// Lets each player see their own value. Nobody sees anyone else's.
    var isShared: Bool = false

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \StatValue.stat)
    var values: [StatValue]?

    init(name: String, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.sortOrder = sortOrder
    }
}

/// One player's row for one stat, as the GM filled it in. `StatLine` reads and
/// writes it.
@Model
final class StatValue {
    var id: UUID = UUID()
    /// The value. Without one the stat isn't tracked for that player.
    var text: String = ""
    var maximum: Int?
    var minimum: Int?
    /// For the GM only.
    var note: String = ""

    var stat: Stat?
    var player: Player?

    init(text: String) {
        self.id = UUID()
        self.text = text
    }
}

// MARK: - A player's table

extension Player {
    /// The cells of the columns that are switched on. A limit in a hidden
    /// column would stop a number for no visible reason.
    func line(for stat: Stat) -> StatLine {
        guard let value = value(for: stat) else { return StatLine() }
        let columns = campaign?.statColumns ?? []
        return StatLine(entry: StatEntry(value.text),
                        maximum: columns.contains(.maximum) ? value.maximum : nil,
                        minimum: columns.contains(.minimum) ? value.minimum : nil,
                        note: columns.contains(.note) ? value.note : "")
    }

    /// Leaves what is in hidden columns alone. Typing 24/31 shows the column
    /// that the 31 belongs in.
    func setLine(_ line: StatLine, for stat: Stat) {
        guard line != self.line(for: stat) else { return }
        if line.maximum != nil { campaign?.statColumns.insert(.maximum) }
        let columns = campaign?.statColumns ?? []
        let value = value(for: stat) ?? addValue(for: stat)
        value.text = line.entry?.text ?? ""
        if columns.contains(.maximum) { value.maximum = line.maximum }
        if columns.contains(.minimum) { value.minimum = line.minimum }
        if columns.contains(.note) { value.note = line.note }
    }

    private func value(for stat: Stat) -> StatValue? {
        (statValues ?? []).first { $0.stat?.id == stat.id && !$0.isDeleted }
    }

    private func addValue(for stat: Stat) -> StatValue {
        let value = StatValue(text: "")
        modelContext?.insert(value)
        value.stat = stat
        value.player = self
        return value
    }
}

// MARK: - A campaign's stats

extension Campaign {
    /// Which optional columns every player's table has.
    var statColumns: StatColumns {
        get { StatColumns(rawValue: statColumnsRaw) }
        set { statColumnsRaw = newValue.rawValue }
    }

    /// In the GM's order.
    var orderedStats: [Stat] {
        (stats ?? []).sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
    }

    @discardableResult
    func addStat(named name: String) -> Stat {
        let stat = Stat(name: name, sortOrder: (orderedStats.last?.sortOrder ?? -1) + 1)
        modelContext?.insert(stat)
        stat.campaign = self
        return stat
    }

    /// Swaps a stat with its neighbour, one place earlier or later.
    func moveStat(_ stat: Stat, by step: Int) {
        var order = orderedStats
        guard let index = order.firstIndex(where: { $0.id == stat.id }), order.indices.contains(index + step) else { return }
        order.swapAt(index, index + step)
        for (place, stat) in order.enumerated() where stat.sortOrder != place { stat.sortOrder = place }
    }
}
