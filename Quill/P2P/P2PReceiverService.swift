import Foundation
import SwiftData

/// Handles receiving P2P push payloads and applying them to the local SwiftData store.
/// Implements full replace-or-insert with manifest-based pruning.
@MainActor
enum P2PReceiverService {

    /// Apply a received push payload, creating or updating a .received campaign.
    /// Returns the campaign that was created/updated.
    @discardableResult
    static func applyPayload(
        _ payload: P2PSerializer.PushPayload,
        hostName: String,
        modelContext: ModelContext
    ) throws -> Campaign {
        // Find existing received campaign or create new one
        let campaignID = payload.campaignID
        let campaign = findOrCreateReceivedCampaign(id: campaignID, modelContext: modelContext)

        campaign.name = payload.campaignName
        campaign.source = .received
        campaign.sourceHostName = hostName
        campaign.modifiedAt = payload.pushDate

        // Apply calendar
        applyCalendar(payload.calendarSystem, to: campaign, context: modelContext)

        // Apply clocks (replace all)
        replaceClocks(payload.clocks, in: campaign, context: modelContext)

        // Apply events (replace all)
        replaceEvents(payload.events, in: campaign, context: modelContext)

        // Apply entity types (replace all)
        replaceEntityTypes(payload.entityTypes, in: campaign, context: modelContext)

        // Apply entities (replace-or-insert, prune missing)
        replaceEntities(payload.entities, in: campaign, context: modelContext)

        // Apply mechanics
        replaceMechanics(payload.mechanics, in: campaign, context: modelContext)

        try modelContext.save()
        return campaign
    }

    // MARK: - Helpers

    private static func findOrCreateReceivedCampaign(id: String, modelContext: ModelContext) -> Campaign {
        // Try to find existing received campaign with this ID
        let descriptor = FetchDescriptor<Campaign>()
        let campaigns = (try? modelContext.fetch(descriptor)) ?? []

        if let existing = campaigns.first(where: { $0.id.uuidString == id && $0.source == .received }) {
            return existing
        }

        let campaign = Campaign(name: "")
        if let uuid = UUID(uuidString: id) {
            campaign.id = uuid
        }
        campaign.source = .received
        modelContext.insert(campaign)
        return campaign
    }

    private static func applyCalendar(_ payload: P2PSerializer.CalendarPayload?, to campaign: Campaign, context: ModelContext) {
        guard let payload else {
            // Remove calendar if payload doesn't have one
            if let existing = campaign.calendarSystem {
                context.delete(existing)
                campaign.calendarSystem = nil
            }
            return
        }

        let cal = campaign.calendarSystem ?? CalendarSystem()
        cal.epochName = payload.epochName
        cal.startingYear = payload.startingYear
        cal.months = payload.months
        cal.weekDays = payload.weekDays
        cal.cycles = payload.cycles
        cal.currentDate = payload.currentDate

        if campaign.calendarSystem == nil {
            cal.campaign = campaign
            campaign.calendarSystem = cal
            context.insert(cal)
        }
    }

    private static func replaceClocks(_ payloads: [P2PSerializer.ClockPayload], in campaign: Campaign, context: ModelContext) {
        // Delete existing clocks
        for clock in campaign.allClocks {
            context.delete(clock)
        }

        // Insert new ones
        for (index, payload) in payloads.enumerated() {
            let clock = Clock(name: payload.name, segments: payload.totalSegments, description: payload.description)
            if let uuid = UUID(uuidString: payload.id) {
                clock.id = uuid
            }
            if let fillStrings = payload.segmentFills {
                clock.segmentFills = fillStrings.compactMap { SegmentFill(rawValue: $0) }
            } else {
                // Legacy fallback: treat all fills as successes
                clock.segmentFills = Array(repeating: .success, count: payload.filledSegments)
            }
            clock.sortOrder = index
            clock.campaign = campaign
            context.insert(clock)
        }
    }
    
    private static func replaceEventTypes(_ payloads: [P2PSerializer.EventTypePayload], in campaign: Campaign, context: ModelContext) {
        // Delete existing
        for et in campaign.allEventTypes {
            context.delete(et)
        }
        // Insert new
        for (index, payload) in payloads.enumerated() {
            let et = EventType(name: payload.name, iconName: payload.iconName, colorHex: payload.colorHex, sortOrder: index)
            if let uuid = UUID(uuidString: payload.id) { et.id = uuid }
            et.campaign = campaign
            context.insert(et)
        }
    }

    private static func replaceEvents(_ payloads: [P2PSerializer.EventPayload], in campaign: Campaign, context: ModelContext) {
        for event in campaign.allEvents {
            context.delete(event)
        }

        for (index, payload) in payloads.enumerated() {
            let event = CalendarEvent(
                name: payload.name,
                category: EventCategory(rawValue: payload.category) ?? .narrative,
                startDate: payload.startDate
            )
            if let uuid = UUID(uuidString: payload.id) {
                event.id = uuid
            }
            event.eventDescription = payload.description
            event.endDate = payload.endDate
            event.entityReferenceIDs = payload.entityReferenceIDs.compactMap { UUID(uuidString: $0) }
            event.associatedClockID = payload.associatedClockID.flatMap { UUID(uuidString: $0) }
            event.eventTypeID = payload.eventTypeID.flatMap { UUID(uuidString: $0) }
            event.sortOrder = index
            event.campaign = campaign
            context.insert(event)
        }
    }

    private static func replaceEntityTypes(_ payloads: [P2PSerializer.EntityTypePayload], in campaign: Campaign, context: ModelContext) {
        for entityType in campaign.allEntityTypes {
            context.delete(entityType)
        }

        for (index, payload) in payloads.enumerated() {
            let entityType = EntityType(
                name: payload.name,
                description: payload.description,
                iconName: payload.iconName,
                colorHex: payload.colorHex
            )
            if let uuid = UUID(uuidString: payload.id) {
                entityType.id = uuid
            }
            entityType.sortOrder = index
            entityType.campaign = campaign
            context.insert(entityType)
        }
    }

    private static func replaceEntities(_ payloads: [P2PSerializer.EntityPayload], in campaign: Campaign, context: ModelContext) {
        // Prune: delete existing entities not in the manifest
        let manifestIDs = Set(payloads.compactMap { UUID(uuidString: $0.id) })
        for entity in campaign.allEntityInstances {
            if !manifestIDs.contains(entity.id) {
                context.delete(entity)
            }
        }

        // Replace-or-insert each entity
        for payload in payloads {
            guard let entityUUID = UUID(uuidString: payload.id) else { continue }

            // Find or create
            let entity: EntityInstance
            if let existing = campaign.allEntityInstances.first(where: { $0.id == entityUUID }) {
                entity = existing
                // Clear old property values
                for val in entity.allPropertyValues {
                    context.delete(val)
                }
            } else {
                entity = EntityInstance(name: payload.name)
                entity.id = entityUUID
                entity.campaign = campaign
                context.insert(entity)
            }

            entity.name = payload.name
            entity.instanceDescription = payload.description
            entity.isRetired = payload.isRetired

            // Link to entity type
            if let typeUUID = UUID(uuidString: payload.entityTypeID) {
                entity.entityType = campaign.allEntityTypes.first { $0.id == typeUUID }
            }

            entity.modifiedAt = Date()
        }
    }

    private static func replaceMechanics(_ payloads: [P2PSerializer.MechanicPayload], in campaign: Campaign, context: ModelContext) {
        for mech in campaign.allMechanics {
            context.delete(mech)
        }

        for (index, payload) in payloads.enumerated() {
            let mech = ResolutionMechanic(name: payload.name, description: payload.procedureDescription, notes: payload.notes)
            if let uuid = UUID(uuidString: payload.id) {
                mech.id = uuid
            }
            mech.sortOrder = index
            mech.campaign = campaign
            context.insert(mech)
        }
    }
}
