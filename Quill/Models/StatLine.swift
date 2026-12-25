import Foundation

/// The columns of a player's table that a GM can do without.
nonisolated struct StatColumns: OptionSet, Hashable {
    let rawValue: Int

    static let maximum = StatColumns(rawValue: 1)
    static let minimum = StatColumns(rawValue: 2)
    static let note = StatColumns(rawValue: 4)

    static let choices: [(column: StatColumns, name: String)] = [(.maximum, "Max"), (.minimum, "Min"), (.note, "Note")]
}

/// One stat of one player: a row of their table.
nonisolated struct StatLine: Equatable {
    /// Nil when the stat isn't tracked for this player.
    var entry: StatEntry?
    var maximum: Int?
    var minimum: Int?
    /// Only the GM sees it.
    var note = ""

    var isTracked: Bool { entry != nil }

    /// The value in one piece, such as "24/31".
    var text: String {
        if case .number(let number) = entry, let maximum { return "\(number)/\(maximum)" }
        return entry?.text ?? ""
    }

    /// Up or down by some amount. A die moves one size at a time. Returns nil
    /// if it can't move that way.
    func moved(by change: Int) -> StatLine? {
        var line = self
        switch entry {
        case .number(let number):
            var result = number + change
            // Something already past an end stays there until it comes back.
            if change > 0, let maximum { result = min(result, max(number, maximum)) }
            // With a maximum, a number counts what is left, down to nothing.
            if change < 0, let minimum = minimum ?? maximum.map({ min(0, $0) }) { result = max(result, min(number, minimum)) }
            if result == number { return nil }
            line.entry = .number(result)
        case .die(let die):
            guard let next = change > 0 ? die.larger : die.smaller else { return nil }
            line.entry = .die(next)
        case .words, nil:
            return nil
        }
        return line
    }

    /// What typing in the value leaves. "24/31" fills in the maximum too, and
    /// "-7" takes 7 away. The other cells keep what they have.
    func typing(_ typed: String) -> StatLine {
        var line = self
        let parts = typed.split(separator: "/", omittingEmptySubsequences: false).map { StatEntry.number(String($0)) }
        if parts.count == 2, let number = parts[0], let maximum = parts[1], maximum > 0 {
            line.entry = .number(number)
            line.maximum = maximum
            return line
        }
        line.entry = StatEntry(typed)
        if case .number(let change) = line.entry, case .number(let current) = entry, let sign = typed.trimmed.first,
           // Below zero, a minus sign is part of the number.
           sign == "+" || (StatEntry.minusSigns.contains(sign) && current >= 0) {
            return moved(by: change) ?? self
        }
        return line
    }

    /// Tidies a typed maximum or minimum. Empty clears it, and anything that
    /// isn't a whole number brings back the old one.
    static func tidyLimit(_ typed: String) -> String? {
        typed.trimmed.isEmpty ? "" : StatEntry.number(typed).map { String($0) }
    }
}
