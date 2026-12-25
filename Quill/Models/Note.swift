import Foundation
import SwiftData

/// An idea in the GM's bank. Notes can't be shared. To show one to players,
/// the GM makes something from it.
@Model
final class Note: Archivable, Taggable, Pictured {
    var id: UUID = UUID()
    var text: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    @Attribute(.externalStorage)
    var imageData: Data?
    var imageWidth: Int = 0
    var imageHeight: Int = 0

    var campaign: Campaign?
    var tags: [Tag]?

    // What came of this note, or what the GM attached it to.
    @Relationship(inverse: \CalendarEvent.notes)
    var events: [CalendarEvent]?
    @Relationship(inverse: \StoryThread.notes)
    var threads: [StoryThread]?
    @Relationship(inverse: \Track.notes)
    var tracks: [Track]?
    @Relationship(inverse: \Handout.notes)
    var handouts: [Handout]?

    /// The first line that has something on it.
    var title: String { split.title }

    /// Everything after the title.
    var body: String { split.body }

    var isUsed: Bool {
        !(events ?? []).isEmpty || !(threads ?? []).isEmpty || !(tracks ?? []).isEmpty || !(handouts ?? []).isEmpty
    }

    private var split: (title: String, body: String) {
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return (lines.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "",
                lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : "")
    }

    init(text: String = "") {
        self.id = UUID()
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
