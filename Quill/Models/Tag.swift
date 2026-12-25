import Foundation
import SwiftData

/// The GM's own label for notes, events, threads and handouts. Players never
/// see tags, because a name can give something away.
@Model
final class Tag {
    enum Color: String, CaseIterable, Identifiable, Decodable {
        case blue, purple, pink, red, orange, yellow, green, gray
        var id: Self { self }
        var name: String { rawValue.capitalized }
    }

    var id: UUID = UUID()
    var name: String = ""
    var colorRaw: String = Color.gray.rawValue
    var createdAt: Date = Date()

    var campaign: Campaign?

    @Relationship(inverse: \Note.tags)
    var notes: [Note]?
    @Relationship(inverse: \CalendarEvent.tags)
    var events: [CalendarEvent]?
    @Relationship(inverse: \StoryThread.tags)
    var threads: [StoryThread]?
    @Relationship(inverse: \Handout.tags)
    var handouts: [Handout]?

    var color: Color {
        get { Color(rawValue: colorRaw) ?? .gray }
        set { colorRaw = newValue.rawValue }
    }

    init(name: String, color: Color = .gray) {
        self.id = UUID()
        self.name = name
        self.colorRaw = color.rawValue
        self.createdAt = Date()
    }
}
