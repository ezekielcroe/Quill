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

/// One player's value for one stat, as the GM typed it. Without one, or with
/// an empty one, the stat isn't tracked for that player.
@Model
final class StatValue {
    var id: UUID = UUID()
    var text: String = ""

    var stat: Stat?
    var player: Player?

    init(text: String) {
        self.id = UUID()
        self.text = text
    }
}

// MARK: - A player's values

extension Player {
    func entry(for stat: Stat) -> StatEntry? { value(for: stat).flatMap { StatEntry($0.text) } }

    /// Nil stops tracking the stat for this player.
    func setEntry(_ entry: StatEntry?, for stat: Stat) {
        if let old = value(for: stat) {
            // Emptied, not deleted, so that Undo can bring it back.
            old.text = entry?.text ?? ""
        } else if let entry {
            let value = StatValue(text: entry.text)
            modelContext?.insert(value)
            value.stat = stat
            value.player = self
        }
    }

    private func value(for stat: Stat) -> StatValue? {
        (statValues ?? []).first { $0.stat?.id == stat.id && !$0.isDeleted }
    }
}

// MARK: - A campaign's stats

extension Campaign {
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
