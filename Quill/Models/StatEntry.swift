import Foundation

/// What the GM typed for a stat. One box takes a number, a number out of a
/// maximum, a die or a few words, so a stat needs nothing but a name.
enum StatEntry: Equatable {
    case number(Int, maximum: Int?)
    case die(Die)
    case words(String)

    /// Nil when nothing was typed, which means the stat isn't tracked.
    init?(_ typed: String) {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let parts = text.split(separator: "/", omittingEmptySubsequences: false).map { Self.number(String($0)) }
        if parts.count == 1, let number = parts[0] {
            self = .number(number, maximum: nil)
        } else if parts.count == 2, let number = parts[0], let maximum = parts[1], maximum > 0 {
            self = .number(number, maximum: maximum)
        } else if let die = Die.allCases.first(where: { $0.name == text.lowercased() }) {
            self = .die(die)
        } else {
            self = .words(text)
        }
    }

    /// "15", "24/31", "d8" or the words.
    var text: String {
        switch self {
        case .number(let number, let maximum): maximum.map { "\(number)/\($0)" } ?? "\(number)"
        case .die(let die): die.name
        case .words(let words): words
        }
    }

    /// One tap can change a number or a die, but not words.
    var hasSteps: Bool {
        if case .words = self { false } else { true }
    }

    /// Up or down by some amount. A die moves one size at a time. Returns
    /// nil if it can't move that way.
    func moved(by change: Int) -> StatEntry? {
        switch self {
        case .number(let number, let maximum):
            var result = number + change
            if let maximum {
                // Something already past an end stays there until it comes back.
                result = change > 0 ? min(result, max(number, maximum)) : max(result, min(number, 0))
            }
            return result == number ? nil : .number(result, maximum: maximum)
        case .die(let die):
            return (change > 0 ? die.larger : die.smaller).map(StatEntry.die)
        case .words:
            return nil
        }
    }

    /// What typing over an entry leaves. "-7" takes 7 away, and a number by
    /// itself keeps the maximum.
    static func typed(_ typed: String, over old: StatEntry?) -> StatEntry? {
        guard let new = StatEntry(typed) else { return nil }
        guard case .number(let number, maximum: nil) = new, let old, case .number(let current, let maximum) = old else {
            return new
        }
        let sign = typed.trimmingCharacters(in: .whitespacesAndNewlines).first
        // Below zero, a minus sign is part of the number.
        if sign == "+" || (sign.map(minusSigns.contains) == true && current >= 0) {
            return old.moved(by: number) ?? old
        }
        return .number(number, maximum: maximum)
    }

    private static let minusSigns: [Character] = ["-", "−", "–"]

    /// Whole numbers short enough that adding them can't overflow.
    private static func number(_ text: String) -> Int? {
        var digits = text.trimmingCharacters(in: .whitespaces)
        if let first = digits.first, minusSigns.contains(first) { digits = "-" + digits.dropFirst() }
        return digits.count <= 9 ? Int(digits) : nil
    }
}
