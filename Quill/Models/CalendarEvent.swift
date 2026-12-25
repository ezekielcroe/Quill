import Foundation
import SwiftData

/// Something that happened, or will. It can move several threads.
@Model
final class CalendarEvent: Shareable, Taggable {
    var id: UUID = UUID()
    var name: String = ""
    var text: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    /// Days since the calendar's first day, so changing the calendar never
    /// moves an event. Without a start, the event has no date yet.
    var startEpochDay: Int?
    var endEpochDay: Int?

    var campaign: Campaign?
    var tags: [Tag]?
    var notes: [Note]?

    @Relationship(inverse: \StoryThread.events)
    var threads: [StoryThread]?
    @Relationship(inverse: \Handout.event)
    var handouts: [Handout]?

    func happens(on day: Int) -> Bool {
        guard let start = startEpochDay else { return false }
        return (start...max(start, endEpochDay ?? start)).contains(day)
    }

    init(name: String, text: String = "", startEpochDay: Int? = nil) {
        self.id = UUID()
        self.name = name
        self.text = text
        self.startEpochDay = startEpochDay
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension [CalendarEvent] {
    /// Earliest first, with undated events last.
    var inOrder: [CalendarEvent] {
        sorted { ($0.startEpochDay ?? .max, $0.createdAt) < ($1.startEpochDay ?? .max, $1.createdAt) }
    }
}
