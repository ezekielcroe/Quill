import Foundation
import SwiftData

/// Something the GM tracks for every player, such as hit points. A campaign
/// can have none.
@Model
final class Stat {
    enum Kind: String, CaseIterable, Identifiable {
        /// A plain number.
        case number
        /// A number out of a maximum.
        case pool
        /// A few words, which also covers dice such as d8.
        case words
        var id: Self { self }
    }

    var id: UUID = UUID()
    var name: String = ""
    var kindRaw: String = Kind.number.rawValue
    var sortOrder: Int = 0

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \StatValue.stat)
    var values: [StatValue]?

    var kind: Kind { Kind(rawValue: kindRaw) ?? .number }

    init(name: String, kind: Kind = .number, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.sortOrder = sortOrder
    }
}

/// One player's value for one stat. A player without one isn't tracked.
@Model
final class StatValue {
    var id: UUID = UUID()
    var number: Int = 0
    var maximum: Int = 0
    var words: String = ""

    var stat: Stat?
    var player: Player?

    init(number: Int = 0, maximum: Int = 0, words: String = "") {
        self.id = UUID()
        self.number = number
        self.maximum = maximum
        self.words = words
    }
}
