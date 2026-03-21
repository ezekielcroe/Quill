import Foundation
import SwiftData

/// The top-level organizational unit. Contains all system definitions,
/// entity instances, temporal data, and resolution mechanics for a single game.
@Model
final class Campaign {
    var id: UUID = UUID()
    var name: String = ""
    var campaignDescription: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    /// "local" or "received" — determines read-write vs read-only.
    var sourceRaw: String = CampaignSource.local.rawValue

    /// If received, the name of the host who pushed this campaign.
    var sourceHostName: String?

    // MARK: - Relationships

    @Relationship(deleteRule: .cascade, inverse: \TraitGroup.campaign)
    var traitGroups: [TraitGroup]?

    @Relationship(deleteRule: .cascade, inverse: \EntityType.campaign)
    var entityTypes: [EntityType]?

    @Relationship(deleteRule: .cascade, inverse: \EntityInstance.campaign)
    var entityInstances: [EntityInstance]?

    @Relationship(deleteRule: .cascade, inverse: \CalendarSystem.campaign)
    var calendarSystem: CalendarSystem?

    @Relationship(deleteRule: .cascade, inverse: \Clock.campaign)
    var clocks: [Clock]?

    @Relationship(deleteRule: .cascade, inverse: \CalendarEvent.campaign)
    var events: [CalendarEvent]?

    @Relationship(deleteRule: .cascade, inverse: \EventType.campaign)
    var eventTypes: [EventType]?

    var allEventTypes: [EventType] { eventTypes ?? [] }

    var sortedEventTypes: [EventType] {
        allEventTypes.sorted { $0.sortOrder < $1.sortOrder }
    }

    @Relationship(deleteRule: .cascade, inverse: \ResolutionMechanic.campaign)
    var resolutionMechanics: [ResolutionMechanic]?

    // MARK: - Convenience Accessors (nil-coalescing for CloudKit compatibility)

    var allTraitGroups: [TraitGroup] { traitGroups ?? [] }
    var allEntityTypes: [EntityType] { entityTypes ?? [] }
    var allEntityInstances: [EntityInstance] { entityInstances ?? [] }
    var allClocks: [Clock] { clocks ?? [] }
    var allEvents: [CalendarEvent] { events ?? [] }
    var allMechanics: [ResolutionMechanic] { resolutionMechanics ?? [] }

    // MARK: - Computed

    var source: CampaignSource {
        get { CampaignSource(rawValue: sourceRaw) ?? .local }
        set { sourceRaw = newValue.rawValue }
    }

    var isReadOnly: Bool { source == .received }

    // MARK: - Init

    init(name: String, description: String = "") {
        self.id = UUID()
        self.name = name
        self.campaignDescription = description
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.sourceRaw = CampaignSource.local.rawValue
    }
}
