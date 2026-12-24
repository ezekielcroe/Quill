import Foundation
import SwiftData

// MARK: - Push Receiver

/// Applies a decoded push to the local store as a .received campaign.
/// Rehydrates everything the old receiver dropped: trait groups, property
/// definitions, property values, threads, clocks, and all link records.
/// Upserts by ID so player-side identity is stable across pushes, and
/// returns a change report that feeds the "what's new" view.
@MainActor
enum PushReceiver {

    struct ChangeReport {
        var newEntityIDs: Set<UUID> = []
        var updatedEntityIDs: Set<UUID> = []
        var newEventIDs: Set<UUID> = []
        var updatedThreadIDs: Set<UUID> = []
        var hasChanges: Bool {
            !newEntityIDs.isEmpty || !updatedEntityIDs.isEmpty
                || !newEventIDs.isEmpty || !updatedThreadIDs.isEmpty
        }
    }

    struct Result {
        let campaign: Campaign
        let changes: ChangeReport
        /// Image hashes in the manifest that this device lacks; the
        /// session layer requests these via MCSession resource transfer.
        let missingImageHashes: [String]
    }

    /// Apply a push. All mutation runs with undo registration disabled —
    /// ⌘Z must never revert received data.
    @discardableResult
    static func apply(
        _ push: PayloadV2.Push,
        hostName: String,
        context: ModelContext
    ) throws -> Result {
        try context.performWithoutUndo {
            let campaign = try findOrCreateReceivedCampaign(id: push.campaignID, context: context)

            // Snapshot pre-apply state for the change report.
            let previousEntityDates = Dictionary(
                uniqueKeysWithValues: campaign.allEntityInstances.map { ($0.id, $0.modifiedAt) }
            )
            let previousEventIDs = Set(campaign.allEvents.map(\.id))
            let previousThreadDates = Dictionary(
                uniqueKeysWithValues: campaign.allThreads.map { ($0.id, $0.modifiedAt) }
            )

            campaign.name = push.campaignName
            campaign.campaignDescription = push.campaignDescription
            campaign.source = .received
            campaign.sourceHostName = hostName
            campaign.modifiedAt = push.pushDate

            applyCalendar(push.calendar, to: campaign, context: context)
            let eventTypes = upsertEventTypes(push.eventTypes, in: campaign, context: context)
            let definitions = upsertSchema(
                traitGroups: push.traitGroups,
                entityTypes: push.entityTypes,
                in: campaign, context: context
            )
            let entities = upsertEntities(
                push.entities,
                definitions: definitions,
                in: campaign, context: context
            )
            let threads = upsertThreads(push.threads, in: campaign, context: context)
            upsertClocks(push.clocks, threads: threads, in: campaign, context: context)
            let events = upsertEvents(push.events, eventTypes: eventTypes, in: campaign, context: context)
            upsertMechanics(push.mechanics, in: campaign, context: context)
            rebuildLinks(push, events: events, entities: entities, threads: threads)

            try context.save()

            // Change report.
            var report = ChangeReport()
            for entity in campaign.allEntityInstances {
                if let previous = previousEntityDates[entity.id] {
                    if entity.modifiedAt > previous { report.updatedEntityIDs.insert(entity.id) }
                } else {
                    report.newEntityIDs.insert(entity.id)
                }
            }
            report.newEventIDs = Set(campaign.allEvents.map(\.id)).subtracting(previousEventIDs)
            for thread in campaign.allThreads {
                if let previous = previousThreadDates[thread.id], thread.modifiedAt > previous {
                    report.updatedThreadIDs.insert(thread.id)
                }
            }

            // Image reconciliation list.
            let localHashes = Set(campaign.allImageAssets.map(\.contentHash))
            let missing = push.imageManifest
                .map(\.contentHash)
                .filter { !localHashes.contains($0) }

            return Result(campaign: campaign, changes: report, missingImageHashes: missing)
        }
    }

    // MARK: - Campaign

    private static func findOrCreateReceivedCampaign(id: String, context: ModelContext) throws -> Campaign {
        guard let uuid = UUID(uuidString: id) else {
            throw PayloadV2.DecodeError.malformed("Invalid campaign ID")
        }
        let descriptor = FetchDescriptor<Campaign>(
            predicate: #Predicate { $0.id == uuid && $0.sourceRaw == "received" }
        )
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let campaign = Campaign(name: "")
        campaign.id = uuid
        campaign.source = .received
        context.insert(campaign)
        return campaign
    }

    // MARK: - Calendar

    private static func applyCalendar(_ payload: PayloadV2.CalendarPayload?, to campaign: Campaign, context: ModelContext) {
        guard let payload else {
            if let existing = campaign.calendarSystem {
                context.delete(existing)
                campaign.calendarSystem = nil
            }
            return
        }
        let cal = campaign.calendarSystem ?? {
            let created = CalendarSystem()
            created.campaign = campaign
            campaign.calendarSystem = created
            context.insert(created)
            return created
        }()
        cal.epochName = payload.epochName
        cal.startingYear = payload.startingYear
        cal.months = payload.months
        cal.weekDays = payload.weekDays
        cal.cycles = payload.cycles
        cal.currentEpochDay = payload.currentEpochDay
        cal.structureVersion = payload.structureVersion
    }

    // MARK: - Generic upsert-and-prune

    /// Upsert incoming records by ID into an existing set; delete local
    /// records absent from the manifest. Returns [UUID: Model] for link
    /// resolution.
    private static func reconcile<Model: PersistentModel, Payload>(
        incoming: [Payload],
        existing: [Model],
        id idOf: (Payload) -> String,
        modelID: (Model) -> UUID,
        create: (Payload, UUID) -> Model,
        update: (Model, Payload) -> Void,
        context: ModelContext
    ) -> [UUID: Model] {
        let incomingIDs = Set(incoming.compactMap { UUID(uuidString: idOf($0)) })
        for record in existing where !incomingIDs.contains(modelID(record)) {
            context.delete(record)
        }
        var existingByID = Dictionary(uniqueKeysWithValues: existing.map { (modelID($0), $0) })
        var result: [UUID: Model] = [:]
        for payload in incoming {
            guard let uuid = UUID(uuidString: idOf(payload)) else { continue }
            let model: Model
            if let found = existingByID[uuid] {
                model = found
            } else {
                model = create(payload, uuid)
                context.insert(model)
                existingByID[uuid] = model
            }
            update(model, payload)
            result[uuid] = model
        }
        return result
    }

    // MARK: - Event Types

    private static func upsertEventTypes(
        _ payloads: [PayloadV2.EventTypePayload],
        in campaign: Campaign, context: ModelContext
    ) -> [UUID: EventType] {
        reconcile(
            incoming: payloads,
            existing: campaign.allEventTypes,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let et = EventType(name: payload.name)
                et.id = uuid
                et.campaign = campaign
                return et
            },
            update: { et, payload in
                et.name = payload.name
                et.iconName = payload.iconName
                et.colorHex = payload.colorHex
                et.sortOrder = payload.sortOrder
                et.seedKey = payload.seedKey
            },
            context: context
        )
    }

    // MARK: - Schema

    private static func upsertSchema(
        traitGroups: [PayloadV2.TraitGroupPayload],
        entityTypes: [PayloadV2.EntityTypePayload],
        in campaign: Campaign, context: ModelContext
    ) -> [UUID: PropertyDefinition] {
        var allDefinitions: [UUID: PropertyDefinition] = [:]

        let groups = reconcile(
            incoming: traitGroups,
            existing: campaign.allTraitGroups,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let group = TraitGroup(name: payload.name)
                group.id = uuid
                group.campaign = campaign
                return group
            },
            update: { group, payload in
                group.name = payload.name
                group.groupDescription = payload.groupDescription
                group.sortOrder = payload.sortOrder
            },
            context: context
        )

        // Properties inside each group.
        for payload in traitGroups {
            guard let groupID = UUID(uuidString: payload.id), let group = groups[groupID] else { continue }
            let defs = reconcile(
                incoming: payload.properties,
                existing: group.allProperties,
                id: \.id,
                modelID: \.id,
                create: { defPayload, uuid in
                    let def = PropertyDefinition(
                        name: defPayload.name,
                        type: PropertyType(rawValue: defPayload.type) ?? .text
                    )
                    def.id = uuid
                    def.traitGroup = group
                    return def
                },
                update: { def, defPayload in
                    applyDefinition(defPayload, to: def)
                },
                context: context
            )
            allDefinitions.merge(defs) { a, _ in a }
        }

        // Entity types + inline properties + ordered trait links.
        let types = reconcile(
            incoming: entityTypes,
            existing: campaign.allEntityTypes,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let type = EntityType(name: payload.name)
                type.id = uuid
                type.campaign = campaign
                return type
            },
            update: { type, payload in
                type.name = payload.name
                type.typeDescription = payload.typeDescription
                type.iconName = payload.iconName
                type.colorHex = payload.colorHex
                type.sortOrder = payload.sortOrder
            },
            context: context
        )

        for payload in entityTypes {
            guard let typeID = UUID(uuidString: payload.id), let type = types[typeID] else { continue }

            // Rebuild ordered trait links from scratch (cheap; small N).
            type.traitLinks?.removeAll()
            for (index, groupIDString) in payload.traitGroupIDs.enumerated() {
                guard let groupID = UUID(uuidString: groupIDString), let group = groups[groupID] else { continue }
                let link = EntityTypeTraitLink(entityType: type, traitGroup: group, sortOrder: index)
                if type.traitLinks == nil { type.traitLinks = [] }
                type.traitLinks?.append(link)
            }

            let inlineDefs = reconcile(
                incoming: payload.inlineProperties,
                existing: type.inlineProperties ?? [],
                id: \.id,
                modelID: \.id,
                create: { defPayload, uuid in
                    let def = PropertyDefinition(
                        name: defPayload.name,
                        type: PropertyType(rawValue: defPayload.type) ?? .text
                    )
                    def.id = uuid
                    def.entityType = type
                    return def
                },
                update: { def, defPayload in
                    applyDefinition(defPayload, to: def)
                },
                context: context
            )
            allDefinitions.merge(inlineDefs) { a, _ in a }
        }

        return allDefinitions
    }

    private static func applyDefinition(_ payload: PayloadV2.PropertyDefinitionPayload, to def: PropertyDefinition) {
        def.name = payload.name
        def.propertyDescription = payload.propertyDescription
        def.propertyTypeRaw = payload.type
        def.sortOrder = payload.sortOrder
        def.isDecimal = payload.isDecimal
        def.enumOptions = payload.enumOptions
        def.trackSegments = payload.trackSegments
        def.isTag = payload.isTag
    }

    // MARK: - Entities

    private static func upsertEntities(
        _ payloads: [PayloadV2.EntityPayload],
        definitions: [UUID: PropertyDefinition],
        in campaign: Campaign, context: ModelContext
    ) -> [UUID: EntityInstance] {
        let typesByID = Dictionary(uniqueKeysWithValues: campaign.allEntityTypes.map { ($0.id, $0) })

        let entities = reconcile(
            incoming: payloads,
            existing: campaign.allEntityInstances,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let entity = EntityInstance(name: payload.name, campaign: campaign)
                entity.id = uuid
                return entity
            },
            update: { entity, payload in
                entity.name = payload.name
                entity.instanceDescription = payload.description
                entity.isRetired = payload.isRetired
                entity.modifiedAt = payload.modifiedAt
                entity.entityType = UUID(uuidString: payload.entityTypeID).flatMap { typesByID[$0] }
            },
            context: context
        )

        // Property values: rebuild per entity (values are small; identity
        // of individual value rows carries no meaning player-side).
        for payload in payloads {
            guard let entityID = UUID(uuidString: payload.id), let entity = entities[entityID] else { continue }
            for value in entity.propertyValues ?? [] { context.delete(value) }
            entity.propertyValues = []

            for valuePayload in payload.values {
                guard let defID = UUID(uuidString: valuePayload.propertyDefinitionID),
                      let def = definitions[defID] else { continue }
                let value = PropertyValue(propertyDefinition: def)
                value.entityInstance = entity
                value.numberValue = valuePayload.computedResult ?? valuePayload.numberValue
                value.textValue = valuePayload.textValue
                value.boolValue = valuePayload.boolValue
                value.dieTypeRaw = valuePayload.dieType
                value.dieQuantity = valuePayload.dieQuantity
                value.enumValue = valuePayload.enumValue
                value.trackFilledSegments = valuePayload.trackFilledSegments
                if let refIDString = valuePayload.referencedEntityID,
                   let refID = UUID(uuidString: refIDString) {
                    value.referencedEntity = entities[refID]
                        ?? campaign.allEntityInstances.first { $0.id == refID }
                }
                if let multiRefs = valuePayload.multiReferences {
                    for (index, snapshot) in multiRefs.enumerated() {
                        guard let refID = UUID(uuidString: snapshot.entityID),
                              let target = entities[refID] else { continue }
                        let ref = PropertyValueReference(propertyValue: value, entity: target, sortOrder: index)
                        if value.references == nil { value.references = [] }
                        value.references?.append(ref)
                    }
                }
                entity.propertyValues?.append(value)
            }
        }

        return entities
    }

    // MARK: - Threads / Clocks / Events / Mechanics

    private static func upsertThreads(
        _ payloads: [PayloadV2.ThreadPayload],
        in campaign: Campaign, context: ModelContext
    ) -> [UUID: StoryThread] {
        reconcile(
            incoming: payloads,
            existing: campaign.allThreads,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let thread = StoryThread(name: payload.name)
                thread.id = uuid
                thread.campaign = campaign
                return thread
            },
            update: { thread, payload in
                thread.name = payload.name
                thread.threadDescription = payload.description
                thread.statusRaw = payload.status
                thread.sortOrder = payload.sortOrder
                thread.modifiedAt = payload.modifiedAt
            },
            context: context
        )
    }

    private static func upsertClocks(
        _ payloads: [PayloadV2.ClockPayload],
        threads: [UUID: StoryThread],
        in campaign: Campaign, context: ModelContext
    ) {
        let clocks = reconcile(
            incoming: payloads,
            existing: campaign.allClocks,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let clock = ProgressClock(name: payload.name, segments: payload.totalSegments)
                clock.id = uuid
                clock.campaign = campaign
                return clock
            },
            update: { clock, payload in
                clock.name = payload.name
                clock.clockDescription = payload.description
                clock.totalSegments = payload.totalSegments
                clock.sortOrder = payload.sortOrder
                clock.thread = payload.threadID
                    .flatMap { UUID(uuidString: $0) }
                    .flatMap { threads[$0] }
            },
            context: context
        )

        // Fill state: rebuild ticks to match the payload's fill list.
        for payload in payloads {
            guard let clockID = UUID(uuidString: payload.id), let clock = clocks[clockID] else { continue }
            clock.ticks?.removeAll()
            for (index, fillRaw) in payload.fills.enumerated() {
                guard let fill = SegmentFill(rawValue: fillRaw) else { continue }
                let tick = ClockTick(clock: clock, fill: fill, sequence: index)
                if clock.ticks == nil { clock.ticks = [] }
                clock.ticks?.append(tick)
            }
        }
    }

    private static func upsertEvents(
        _ payloads: [PayloadV2.EventPayload],
        eventTypes: [UUID: EventType],
        in campaign: Campaign, context: ModelContext
    ) -> [UUID: CalendarEvent] {
        reconcile(
            incoming: payloads,
            existing: campaign.allEvents,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let event = CalendarEvent(name: payload.name)
                event.id = uuid
                event.campaign = campaign
                return event
            },
            update: { event, payload in
                event.name = payload.name
                event.eventDescription = payload.description
                event.startEpochDay = payload.startEpochDay
                event.endEpochDay = payload.endEpochDay
                event.sortOrder = payload.sortOrder
                event.modifiedAt = payload.modifiedAt
                event.eventType = payload.eventTypeID
                    .flatMap { UUID(uuidString: $0) }
                    .flatMap { eventTypes[$0] }
            },
            context: context
        )
    }

    private static func upsertMechanics(
        _ payloads: [PayloadV2.MechanicPayload],
        in campaign: Campaign, context: ModelContext
    ) {
        _ = reconcile(
            incoming: payloads,
            existing: campaign.allMechanics,
            id: \.id,
            modelID: \.id,
            create: { payload, uuid in
                let mech = ResolutionMechanic(name: payload.name)
                mech.id = uuid
                mech.campaign = campaign
                return mech
            },
            update: { mech, payload in
                mech.name = payload.name
                mech.procedureDescription = payload.procedureDescription
                mech.notes = payload.notes
                mech.sortOrder = payload.sortOrder
            },
            context: context
        )
    }

    // MARK: - Links

    private static func rebuildLinks(
        _ push: PayloadV2.Push,
        events: [UUID: CalendarEvent],
        entities: [UUID: EntityInstance],
        threads: [UUID: StoryThread]
    ) {
        // Links are cheap rows with no player-side identity — rebuild.
        for event in events.values {
            event.entityLinks?.removeAll()
            event.threadLinks?.removeAll()
        }
        for thread in threads.values {
            thread.entityLinks?.removeAll()
        }

        for link in push.eventEntityLinks {
            guard let event = UUID(uuidString: link.eventID).flatMap({ events[$0] }),
                  let entity = UUID(uuidString: link.entityID).flatMap({ entities[$0] }) else { continue }
            let record = EventEntityLink(
                event: event, entity: entity,
                role: EntityRole(rawValue: link.role) ?? .present,
                sortOrder: link.sortOrder
            )
            if event.entityLinks == nil { event.entityLinks = [] }
            event.entityLinks?.append(record)
        }

        for link in push.eventThreadLinks {
            guard let event = UUID(uuidString: link.eventID).flatMap({ events[$0] }),
                  let thread = UUID(uuidString: link.threadID).flatMap({ threads[$0] }) else { continue }
            let record = EventThreadLink(event: event, thread: thread, note: link.note)
            if event.threadLinks == nil { event.threadLinks = [] }
            event.threadLinks?.append(record)
        }

        for link in push.threadEntityLinks {
            guard let thread = UUID(uuidString: link.threadID).flatMap({ threads[$0] }),
                  let entity = UUID(uuidString: link.entityID).flatMap({ entities[$0] }) else { continue }
            let record = ThreadEntityLink(
                thread: thread, entity: entity,
                role: EntityRole(rawValue: link.role) ?? .cast,
                sortOrder: link.sortOrder
            )
            if thread.entityLinks == nil { thread.entityLinks = [] }
            thread.entityLinks?.append(record)
        }
    }
}
