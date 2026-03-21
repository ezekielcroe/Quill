import Foundation

// MARK: - P2P Serialization

/// Handles serialization of campaign data for P2P push.
/// Uses explicit allowlisting: only Party-Visible trait groups are included.
@MainActor
enum P2PSerializer {

    // MARK: - Payload Structures

    struct PushPayload: Codable {
        let version: Int
        let campaignName: String
        let campaignID: String
        let pushDate: Date
        let calendarSystem: CalendarPayload?
        let clocks: [ClockPayload]
        let events: [EventPayload]
        let eventTypes: [EventTypePayload]
        let entityTypes: [EntityTypePayload]
        let entities: [EntityPayload]
        let mechanics: [MechanicPayload]
    }

    struct CalendarPayload: Codable {
        let epochName: String
        let startingYear: Int
        let months: [CalendarMonth]
        let weekDays: [WeekDay]
        let cycles: [CalendarCycle]
        let currentDate: CalendarDate?
    }

    struct ClockPayload: Codable {
        let id: String
        let name: String
        let description: String
        let totalSegments: Int
        let filledSegments: Int
        let segmentFills: [String]?
    }

    struct EventPayload: Codable {
        let id: String
        let name: String
        let description: String
        let category: String
        let eventTypeID: String?
        let startDate: CalendarDate?
        let endDate: CalendarDate?
        let entityReferenceIDs: [String]
        let associatedClockID: String?
    }

    struct EventTypePayload: Codable {
        let id: String
        let name: String
        let iconName: String
        let colorHex: String
    }

    struct EntityTypePayload: Codable {
        let id: String
        let name: String
        let description: String
        let iconName: String
        let colorHex: String
        let visiblePropertyNames: [String]
    }

    struct EntityPayload: Codable {
        let id: String
        let name: String
        let description: String
        let entityTypeID: String
        let entityTypeName: String
        let isRetired: Bool
        let properties: [PropertyPayload]
    }

    struct PropertyPayload: Codable {
        let name: String
        let type: String
        let traitGroupName: String?
        let value: PropertyValuePayload
    }

    struct PropertyValuePayload: Codable {
        let numberValue: Double?
        let textValue: String?
        let boolValue: Bool?
        let dieType: String?
        let dieQuantity: Int?
        let enumValue: String?
        let trackFilled: Int?
        let trackTotal: Int?
        let referenceEntityID: String?
        let referenceEntityName: String?
        let multiReferenceEntityIDs: [String]?
        let multiReferenceEntityNames: [String]?

        var displayString: String {
            if let n = numberValue { return String(format: "%g", n) }
            if let t = textValue { return t }
            if let b = boolValue { return b ? "Yes" : "No" }
            if let die = dieType {
                let qty = dieQuantity ?? 1
                return qty > 1 ? "\(qty)\(die)" : die
            }
            if let e = enumValue { return e }
            if let filled = trackFilled, let total = trackTotal { return "\(filled)/\(total)" }
            if let name = referenceEntityName { return name }
            if let names = multiReferenceEntityNames, !names.isEmpty {
                return names.joined(separator: ", ")
            }
            return "—"
        }
    }

    struct MechanicPayload: Codable {
        let id: String
        let name: String
        let procedureDescription: String
        let notes: String
    }

    // MARK: - Serialize (GM → Players)

    /// Serialize a campaign for P2P push with visibility filtering.
    /// Only Party-Visible trait groups are included in the payload.
    static func serialize(campaign: Campaign) throws -> Data {
        let payload = PushPayload(
            version: 1,
            campaignName: campaign.name,
            campaignID: campaign.id.uuidString,
            pushDate: Date(),
            calendarSystem: serializeCalendar(campaign.calendarSystem),
            clocks: campaign.allClocks.map { serializeClock($0) },
            events: campaign.allEvents.map { serializeEvent($0) },
            eventTypes: campaign.sortedEventTypes.map { serializeEventType($0) },
            entityTypes: campaign.allEntityTypes.map { serializeEntityType($0, campaign: campaign) },
            entities: campaign.allEntityInstances.compactMap { serializeEntity($0, campaign: campaign) },
            mechanics: campaign.allMechanics.map { serializeMechanic($0) }
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(payload)
    }

    // MARK: - Deserialize (Players ← GM)

    /// Deserialize a received P2P payload into a push payload struct.
    static func deserialize(data: Data) throws -> PushPayload {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PushPayload.self, from: data)
    }

    // MARK: - Apply to Local Store

    /// Apply a received payload to the local SwiftData store as a .received campaign.
    /// Performs full replace-or-insert with manifest-based pruning.
    static func applyPayload(_ payload: PushPayload, hostName: String, to campaign: Campaign, context: Any) {
        campaign.name = payload.campaignName
        campaign.source = .received
        campaign.sourceHostName = hostName
        campaign.modifiedAt = payload.pushDate

        // Apply calendar
        if let calPayload = payload.calendarSystem {
            let cal = campaign.calendarSystem ?? CalendarSystem()
            cal.epochName = calPayload.epochName
            cal.startingYear = calPayload.startingYear
            cal.months = calPayload.months
            cal.weekDays = calPayload.weekDays
            cal.cycles = calPayload.cycles
            cal.currentDate = calPayload.currentDate
            cal.campaign = campaign
            campaign.calendarSystem = cal
        }

        // Note: Full entity/clock/event/eventType hydration into SwiftData objects
        // requires a ModelContext and is implemented in P2PReceiverService.
        // This method handles the campaign-level metadata update.
    }

    // MARK: - Serialization Helpers

    private static func serializeCalendar(_ cal: CalendarSystem?) -> CalendarPayload? {
        guard let cal else { return nil }
        return CalendarPayload(
            epochName: cal.epochName,
            startingYear: cal.startingYear,
            months: cal.months,
            weekDays: cal.weekDays,
            cycles: cal.cycles,
            currentDate: cal.currentDate
        )
    }

    private static func serializeClock(_ clock: Clock) -> ClockPayload {
        ClockPayload(
            id: clock.id.uuidString,
            name: clock.name,
            description: clock.clockDescription,
            totalSegments: clock.totalSegments,
            filledSegments: clock.filledCount,
            segmentFills: clock.segmentFills.map(\.rawValue)
        )
    }

    private static func serializeEvent(_ event: CalendarEvent) -> EventPayload {
        EventPayload(
            id: event.id.uuidString,
            name: event.name,
            description: event.eventDescription,
            category: event.categoryRaw,
            eventTypeID: event.eventTypeID?.uuidString,
            startDate: event.startDate,
            endDate: event.endDate,
            entityReferenceIDs: event.entityReferenceIDs.map(\.uuidString),
            associatedClockID: event.associatedClockID?.uuidString
        )
    }

    private static func serializeEventType(_ eventType: EventType) -> EventTypePayload {
        EventTypePayload(
            id: eventType.id.uuidString,
            name: eventType.name,
            iconName: eventType.iconName,
            colorHex: eventType.colorHex
        )
    }

    private static func serializeEntityType(_ type: EntityType, campaign: Campaign) -> EntityTypePayload {
        let visibleGroups = type.resolvedTraitGroups(from: campaign)
            .filter { $0.defaultVisibility == .partyVisible }
        let visiblePropNames = visibleGroups.flatMap { $0.sortedProperties.map(\.name) }
            + type.sortedInlineProperties.filter { $0.visibility == .partyVisible }.map(\.name)

        return EntityTypePayload(
            id: type.id.uuidString,
            name: type.name,
            description: type.typeDescription,
            iconName: type.iconName,
            colorHex: type.colorHex,
            visiblePropertyNames: visiblePropNames
        )
    }

    private static func serializeMechanic(_ mech: ResolutionMechanic) -> MechanicPayload {
        MechanicPayload(
            id: mech.id.uuidString,
            name: mech.name,
            procedureDescription: mech.procedureDescription,
            notes: mech.notes
        )
    }

    /// Serialize an entity with visibility filtering (allowlist only Party-Visible).
    private static func serializeEntity(_ entity: EntityInstance, campaign: Campaign) -> EntityPayload? {
        guard let entityType = entity.entityType else { return nil }

        let visibleGroups = entityType.resolvedTraitGroups(from: campaign)
            .filter { entity.effectiveVisibility(for: $0) == .partyVisible }

        var properties: [PropertyPayload] = []

        for group in visibleGroups {
            for def in group.sortedProperties {
                if let payload = serializePropertyValue(entity: entity, definition: def, groupName: group.name, campaign: campaign) {
                    properties.append(payload)
                }
            }
        }

        for def in entityType.sortedInlineProperties where def.visibility == .partyVisible {
            if let payload = serializePropertyValue(entity: entity, definition: def, groupName: nil, campaign: campaign) {
                properties.append(payload)
            }
        }

        return EntityPayload(
            id: entity.id.uuidString,
            name: entity.name,
            description: entity.instanceDescription,
            entityTypeID: entityType.id.uuidString,
            entityTypeName: entityType.name,
            isRetired: entity.isRetired,
            properties: properties
        )
    }

    private static func serializePropertyValue(entity: EntityInstance, definition: PropertyDefinition, groupName: String?, campaign: Campaign) -> PropertyPayload? {

        // Computed properties: evaluate formula and send result as a number
        if definition.propertyType == .computed {
            guard let formula = definition.formula else { return nil }
            let numValue: Double? = {
                switch ComputedPropertyEvaluator.evaluate(formula: formula, entity: entity, campaign: campaign) {
                case .success(let v): return v
                case .failure: return nil
                }
            }()
            return PropertyPayload(
                name: definition.name,
                type: "computed",
                traitGroupName: groupName,
                value: PropertyValuePayload(
                    numberValue: numValue,
                    textValue: nil,
                    boolValue: nil,
                    dieType: nil,
                    dieQuantity: nil,
                    enumValue: nil,
                    trackFilled: nil,
                    trackTotal: nil,
                    referenceEntityID: nil,
                    referenceEntityName: nil,
                    multiReferenceEntityIDs: nil,
                    multiReferenceEntityNames: nil
                )
            )
        }

        // All other property types
        let val = entity.value(for: definition)

        var refName: String?
        if let refID = val?.referenceEntityID {
            refName = campaign.allEntityInstances.first { $0.id == refID }?.name
        }

        var multiRefIDs: [String]?
        var multiRefNames: [String]?
        if let val, !val.multiReferenceIDs.isEmpty {
            let ids = val.multiReferenceIDs
            multiRefIDs = ids.map(\.uuidString)
            multiRefNames = ids.compactMap { id in
                campaign.allEntityInstances.first { $0.id == id }?.name
            }
        }

        return PropertyPayload(
            name: definition.name,
            type: definition.propertyTypeRaw,
            traitGroupName: groupName,
            value: PropertyValuePayload(
                numberValue: val?.numberValue,
                textValue: val?.textValue,
                boolValue: val?.boolValue,
                dieType: val?.dieTypeRaw,
                dieQuantity: val?.dieQuantity,
                enumValue: val?.enumValue,
                trackFilled: val?.trackFilledSegments,
                trackTotal: definition.trackSegments,
                referenceEntityID: val?.referenceEntityID?.uuidString,
                referenceEntityName: refName,
                multiReferenceEntityIDs: multiRefIDs,
                multiReferenceEntityNames: multiRefNames
            )
        )
    }
}
