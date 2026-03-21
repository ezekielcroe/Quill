import Foundation
import SwiftData

/// A named progress tracker with a defined number of segments.
/// Each segment is filled as either a success or failure outcome.
/// Visually rendered as segmented circles in the Forged in the Dark style.
/// Standalone objects, advanced manually by the GM.
@Model
final class Clock {
    var id: UUID = UUID()
    var name: String = ""
    var clockDescription: String = ""
    var totalSegments: Int = 4
    var createdAt: Date = Date()
    var sortOrder: Int = 0

    /// Ordered list of segment fills, encoded as JSON array of "success"/"failure" strings.
    /// The length of this array equals the number of filled segments.
    var segmentFillsData: Data?

    // MARK: - Legacy compat
    /// Legacy field kept for SwiftData migration. Not used in new code.
    /// SwiftData lightweight migration allows the field to remain; it will be
    /// ignored once segmentFillsData is populated.
    var filledSegments: Int = 0

    // MARK: - Relationships

    var campaign: Campaign?

    // MARK: - Computed: Segment Fills

    /// The ordered list of fills. Each entry is a success or failure.
    var segmentFills: [SegmentFill] {
        get {
            guard let data = segmentFillsData,
                  let fills = try? JSONDecoder().decode([SegmentFill].self, from: data) else {
                // Legacy migration: if segmentFillsData is nil but filledSegments > 0,
                // treat them all as successes.
                if filledSegments > 0 {
                    return Array(repeating: .success, count: min(filledSegments, totalSegments))
                }
                return []
            }
            return fills
        }
        set {
            segmentFillsData = try? JSONEncoder().encode(newValue)
            // Keep legacy field in sync for any code that reads it directly
            filledSegments = newValue.count
        }
    }

    /// What type of fill is at a specific segment index, or nil if unfilled.
    func fillType(at index: Int) -> SegmentFill? {
        guard index >= 0 && index < segmentFills.count else { return nil }
        return segmentFills[index]
    }

    var filledCount: Int { segmentFills.count }
    var successCount: Int { segmentFills.filter { $0 == .success }.count }
    var failureCount: Int { segmentFills.filter { $0 == .failure }.count }

    var isComplete: Bool { filledCount >= totalSegments }
    var progress: Double { Double(filledCount) / Double(max(totalSegments, 1)) }

    // MARK: - Actions

    /// Fill the next segment as a success.
    func advanceSuccess() {
        guard !isComplete else { return }
        var fills = segmentFills
        fills.append(.success)
        segmentFills = fills
    }

    /// Fill the next segment as a failure.
    func advanceFailure() {
        guard !isComplete else { return }
        var fills = segmentFills
        fills.append(.failure)
        segmentFills = fills
    }

    /// Undo the last fill (regardless of type).
    func undo() {
        var fills = segmentFills
        guard !fills.isEmpty else { return }
        fills.removeLast()
        segmentFills = fills
    }

    /// Remove all fills.
    func reset() {
        segmentFills = []
    }

    // MARK: - Legacy convenience

    /// Old advance() — defaults to success for backward compat.
    func advance(by amount: Int = 1) {
        for _ in 0..<amount { advanceSuccess() }
    }

    /// Old retreat() — maps to undo.
    func retreat(by amount: Int = 1) {
        for _ in 0..<amount { undo() }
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
