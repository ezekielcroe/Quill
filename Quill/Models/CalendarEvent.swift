import Foundation
import SwiftData

/// A record pinned to a date on the campaign's calendar.
/// Session notes are organized as events with the .session category.
@Model
final class CalendarEvent {
    var id: UUID = UUID()
    var name: String = ""
    var eventDescription: String = ""
    var categoryRaw: String = EventCategory.narrative.rawValue

    /// Start date in the custom calendar.
    var startDateData: Data?

    /// Optional end date for date ranges.
    var endDateData: Data?

    /// UUIDs of entity instances referenced by this event.
    var entityReferenceIDs: [UUID] = []

    /// Optional UUID of an associated clock.
    var associatedClockID: UUID?

    var createdAt: Date = Date()
    var sortOrder: Int = 0
    
    /// UUID of the GM-defined event type for this event.
    var eventTypeID: UUID?

    // MARK: - Relationships

    var campaign: Campaign?

    // MARK: - Computed

    var category: EventCategory {
        get { EventCategory(rawValue: categoryRaw) ?? .narrative }
        set { categoryRaw = newValue.rawValue }
    }

    var startDate: CalendarDate? {
        get { CalendarDate.from(startDateData) }
        set { startDateData = newValue?.toData() }
    }

    var endDate: CalendarDate? {
        get { CalendarDate.from(endDateData) }
        set { endDateData = newValue?.toData() }
    }

    var isDateRange: Bool { endDate != nil }
    var isSessionNote: Bool { category == .session }

    /// Resolve referenced entity instances from the campaign.
    func referencedEntities(in campaign: Campaign?) -> [EntityInstance] {
        guard let campaign else { return [] }
        return entityReferenceIDs.compactMap { id in
            campaign.allEntityInstances.first { $0.id == id }
        }
    }

    /// Resolve the associated clock from the campaign.
    func associatedClock(in campaign: Campaign?) -> Clock? {
        guard let campaign, let clockID = associatedClockID else { return nil }
        return campaign.allClocks.first { $0.id == clockID }
    }
    
    /// Resolve the event type from the campaign's event types.
    func resolvedEventType(in campaign: Campaign?) -> EventType? {
        guard let campaign, let typeID = eventTypeID else { return nil }
        return campaign.allEventTypes.first { $0.id == typeID }
    }
    
    // MARK: - Legacy compatibility

    /// Migrate legacy categoryRaw to eventTypeID if needed.
    /// Call this when loading events that still use the old enum.
    func migrateCategory(in campaign: Campaign?) {
        guard eventTypeID == nil, let campaign else { return }
        // Map old category names to new event types
        let legacyName: String
        switch categoryRaw {
        case "session": legacyName = "Session"
        default: legacyName = "Narrative"
        }
        if let matchingType = campaign.allEventTypes.first(where: { $0.name == legacyName }) {
            eventTypeID = matchingType.id
        } else if let firstType = campaign.sortedEventTypes.first {
            eventTypeID = firstType.id
        }
    }

    // MARK: - Init

    init(name: String, category: EventCategory = .narrative, startDate: CalendarDate? = nil) {
        self.id = UUID()
        self.name = name
        self.categoryRaw = category.rawValue
        self.createdAt = Date()
        if let startDate {
            self.startDateData = startDate.toData()
        }
    }
}
