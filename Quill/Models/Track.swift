import Foundation
import SwiftData

nonisolated enum Die: Int, CaseIterable, Identifiable {
    case d4 = 4, d6 = 6, d8 = 8, d10 = 10, d12 = 12

    var id: Self { self }
    var name: String { "d\(rawValue)" }
    var larger: Die? { Die(rawValue: rawValue + 2) }
    var smaller: Die? { Die(rawValue: rawValue - 2) }
}

/// Progress the table can follow: segments to fill, a number, or a pool of
/// dice. Where it stands is always the result of its last step, so taking
/// back a step can't leave the two out of line.
@Model
final class Track: Shareable {
    enum Shape: String, CaseIterable, Identifiable, Decodable {
        case segments, number, dice
        var id: Self { self }
        /// How large a track can be. More segments than this can't be told
        /// apart on a phone.
        var limits: ClosedRange<Int> { self == .segments ? 2...24 : 1...999 }
    }

    var id: UUID = UUID()
    var name: String = ""
    var text: String = ""
    var shapeRaw: String = Shape.segments.rawValue
    /// How many segments there are, or the most a number can reach. A number
    /// without a limit keeps going.
    var limit: Int?
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    var campaign: Campaign?
    var thread: StoryThread?
    var notes: [Note]?

    @Relationship(deleteRule: .cascade, inverse: \TrackStep.track)
    var steps: [TrackStep]?

    var shape: Shape { Shape(rawValue: shapeRaw) ?? .segments }

    // MARK: Where it stands

    /// Oldest first.
    var orderedSteps: [TrackStep] {
        (steps ?? []).sorted { ($0.sequence, $0.createdAt) < ($1.sequence, $1.createdAt) }
    }

    /// Segments filled, or the number.
    var amount: Int { min(orderedSteps.last?.amount ?? 0, limit ?? .max) }

    var dice: [Die] { shape == .dice ? orderedSteps.last?.dice ?? [] : [] }

    var isComplete: Bool { limit.map { amount >= $0 } ?? false }

    /// "3 of 8", "5" or "d6 d8".
    var summary: String {
        if shape == .dice { return dice.isEmpty ? "No dice" : dice.map(\.name).joined(separator: " ") }
        return limit.map { "\(amount) of \($0)" } ?? "\(amount)"
    }

    // MARK: Moving it

    /// Where a move would leave a number or segments, which stay between zero
    /// and the limit.
    private func amount(movedBy change: Int) -> Int { min(max(amount + change, 0), limit ?? .max) }

    func canMove(by change: Int) -> Bool { amount(movedBy: change) != amount }

    /// Returns nil if it can't move that way.
    @discardableResult
    func move(by change: Int) -> TrackStep? {
        canMove(by: change) ? addStep(amount: amount(movedBy: change)) : nil
    }

    @discardableResult
    func setDice(_ dice: [Die]) -> TrackStep {
        addStep(dice: dice.sorted { $0.rawValue < $1.rawValue })
    }

    /// Puts the track back where it was before its last step.
    func undoLastStep() {
        guard let last = orderedSteps.last else { return }
        steps?.removeAll { $0.id == last.id }
        modelContext?.delete(last)
        touch()
    }

    private func addStep(amount: Int = 0, dice: [Die] = []) -> TrackStep {
        let step = TrackStep(sequence: (orderedSteps.last?.sequence ?? -1) + 1, amount: amount, dice: dice)
        modelContext?.insert(step)
        step.track = self
        touch()
        return step
    }

    init(name: String, shape: Shape = .segments, limit: Int? = nil) {
        self.id = UUID()
        self.name = name
        self.shapeRaw = shape.rawValue
        self.limit = shape == .segments ? max(limit ?? 4, 1) : limit
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

/// One move of a track: where it ended up, when, and what moved it.
@Model
final class TrackStep {
    var id: UUID = UUID()
    var sequence: Int = 0
    var createdAt: Date = Date()
    var amount: Int = 0
    var diceRaw: String = ""

    /// What moved it, in the GM's words.
    var reason: String = ""
    /// Players who can see the track see the reason only if this is on.
    var isReasonShared: Bool = false

    var track: Track?

    var dice: [Die] {
        diceRaw.split(separator: " ").compactMap { Int($0).flatMap(Die.init) }
    }

    init(sequence: Int, amount: Int = 0, dice: [Die] = []) {
        self.id = UUID()
        self.sequence = sequence
        self.createdAt = Date()
        self.amount = amount
        self.diceRaw = dice.map { String($0.rawValue) }.joined(separator: " ")
    }
}

extension [Track] {
    /// What is still in use, in the order the GM added them.
    var active: [Track] { filter { !$0.isArchived }.inOrder }
    var inOrder: [Track] { sorted { $0.createdAt < $1.createdAt } }
}
