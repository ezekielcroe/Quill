import Foundation
import SwiftData

/// A letter, clue or picture made to be shown to players. It can belong to
/// one thread or event, or stand alone.
@Model
final class Handout: Shareable, Taggable, Pictured {
    var id: UUID = UUID()
    var name: String = ""
    var text: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    @Attribute(.externalStorage)
    var imageData: Data?
    var imageWidth: Int = 0
    var imageHeight: Int = 0

    var campaign: Campaign?
    var tags: [Tag]?
    var notes: [Note]?
    var thread: StoryThread?
    var event: CalendarEvent?

    enum Owner: Identifiable {
        case thread(StoryThread)
        case event(CalendarEvent)

        var name: String {
            switch self {
            case .thread(let thread): thread.name
            case .event(let event): event.name
            }
        }

        var id: UUID {
            switch self {
            case .thread(let thread): thread.id
            case .event(let event): event.id
            }
        }
    }

    var owner: Owner? {
        get { thread.map(Owner.thread) ?? event.map(Owner.event) }
        set {
            thread = nil
            event = nil
            switch newValue {
            case .thread(let new): thread = new
            case .event(let new): event = new
            case nil: break
            }
        }
    }

    init(name: String, text: String = "") {
        self.id = UUID()
        self.name = name
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
