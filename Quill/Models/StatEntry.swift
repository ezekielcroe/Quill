import Foundation

/// The value of a stat: a number, a die or a few words, so a stat needs
/// nothing but a name.
nonisolated enum StatEntry: Equatable {
    case number(Int)
    case die(Die)
    case words(String)

    /// Nil when nothing was typed.
    init?(_ typed: String) {
        let text = typed.trimmed
        guard !text.isEmpty else { return nil }
        if let number = Self.number(text) {
            self = .number(number)
        } else if let die = Die.allCases.first(where: { $0.name == text.lowercased() }) {
            self = .die(die)
        } else {
            self = .words(text)
        }
    }

    /// "15", "d8" or the words.
    var text: String {
        switch self {
        case .number(let number): "\(number)"
        case .die(let die): die.name
        case .words(let words): words
        }
    }

    /// One tap can change a number or a die, but not words.
    var hasSteps: Bool {
        if case .words = self { false } else { true }
    }

    static let minusSigns: [Character] = ["-", "−", "–"]

    /// Whole numbers short enough that adding them can't overflow.
    static func number(_ text: String) -> Int? {
        var digits = text.trimmed
        if let first = digits.first, minusSigns.contains(first) { digits = "-" + digits.dropFirst() }
        return digits.count <= 9 ? Int(digits) : nil
    }
}
