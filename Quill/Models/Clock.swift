import Foundation
import SwiftData

/// A named progress tracker with a defined number of segments.
/// Visually rendered as segmented circles in the Forged in the Dark style.
/// Standalone objects, advanced manually by the GM.
@Model
final class Clock {
    var id: UUID = UUID()
    var name: String = ""
    var clockDescription: String = ""
    var totalSegments: Int = 4
    var filledSegments: Int = 0
    var createdAt: Date = Date()
    var sortOrder: Int = 0

    // MARK: - Relationships

    var campaign: Campaign?

    // MARK: - Computed

    var isComplete: Bool { filledSegments >= totalSegments }
    var progress: Double { Double(filledSegments) / Double(max(totalSegments, 1)) }

    // MARK: - Actions

    func advance(by amount: Int = 1) {
        filledSegments = min(filledSegments + amount, totalSegments)
    }

    func retreat(by amount: Int = 1) {
        filledSegments = max(filledSegments - amount, 0)
    }

    func reset() {
        filledSegments = 0
    }

    // MARK: - Init

    init(name: String, segments: Int = 4, description: String = "") {
        self.id = UUID()
        self.name = name
        self.totalSegments = max(segments, 1)
        self.clockDescription = description
        self.createdAt = Date()
    }
}
