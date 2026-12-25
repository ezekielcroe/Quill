import Foundation
import SwiftData

/// A storyline the table is following.
@Model
final class StoryThread: Shareable, Taggable {
    var id: UUID = UUID()
    var name: String = ""
    var text: String = ""
    var isResolved: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    var campaign: Campaign?
    var tags: [Tag]?
    var notes: [Note]?
    var events: [CalendarEvent]?

    /// Tracks belong to their thread, and deleting it deletes them.
    @Relationship(deleteRule: .cascade, inverse: \Track.thread)
    var tracks: [Track]?
    @Relationship(inverse: \Handout.thread)
    var handouts: [Handout]?

    var activeTracks: [Track] { (tracks ?? []).active }

    init(name: String, text: String = "") {
        self.id = UUID()
        self.name = name
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension [StoryThread] {
    /// Open threads first, then by name.
    var inOrder: [StoryThread] {
        sorted {
            if $0.isResolved != $1.isResolved { return $1.isResolved }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
