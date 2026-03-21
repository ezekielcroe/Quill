import Foundation
import SwiftData

// MARK: - Quill Bundle Export/Import

/// Handles exporting and importing campaigns as .quill bundles.
/// A .quill file is a directory package containing:
///   manifest.json - Campaign metadata
///   system.json   - Trait groups, entity types, mechanic cards
///   entities.json - All entity instances and their values
///   calendar.json - Calendar definition, events, clocks, event types
///   assets/       - Reserved for future media attachments
@MainActor
enum QuillBundle {

    static let bundleExtension = "quill"

    // MARK: - Manifest

    struct Manifest: Codable {
        let version: Int
        let campaignID: String
        let campaignName: String
        let campaignDescription: String
        let createdAt: Date
        let exportedAt: Date
        let entityCount: Int
        let eventCount: Int
    }

    // MARK: - System Definition

    struct SystemDefinition: Codable {
        let traitGroups: [TraitGroupExport]
        let entityTypes: [EntityTypeExport]
        let mechanics: [MechanicExport]
    }

    struct TraitGroupExport: Codable {
        let id: String
        let name: String
        let description: String
        let sortOrder: Int
        let defaultVisibility: String
        let properties: [PropertyExport]
    }

    struct PropertyExport: Codable {
        let id: String
        let name: String
        let description: String
        let type: String
        let sortOrder: Int
        let visibility: String
        let isDecimal: Bool?
        let isTag: Bool?
        let softMin: Double?
        let softMax: Double?
        let enumOptions: [String]?
        let trackSegments: Int?
        let defaultDieType: String?
        let defaultDieQuantity: Int?
        let allowedEntityTypeID: String?
        let formula: String?
    }

    struct EntityTypeExport: Codable {
        let id: String
        let name: String
        let description: String
        let iconName: String
        let colorHex: String
        let sortOrder: Int
        let defaultVisibility: String
        let traitGroupIDs: [String]
        let inlineProperties: [PropertyExport]
    }

    struct MechanicExport: Codable {
        let id: String
        let name: String
        let procedureDescription: String
        let notes: String
        let sortOrder: Int
        let taggedPropertyIDs: [String]
    }

    // MARK: - Entities

    struct EntitiesExport: Codable {
        let instances: [EntityInstanceExport]
    }

    struct EntityInstanceExport: Codable {
        let id: String
        let name: String
        let description: String
        let entityTypeID: String
        let isRetired: Bool
        let createdAt: Date
        let modifiedAt: Date
        let visibilityOverrides: [String: String]?
        let propertyValues: [PropertyValueExport]
    }

    struct PropertyValueExport: Codable {
        let propertyDefinitionID: String
        let numberValue: Double?
        let textValue: String?
        let boolValue: Bool?
        let dieType: String?
        let dieQuantity: Int?
        let enumValue: String?
        let trackFilledSegments: Int?
        let referenceEntityID: String?
        let multiReferenceEntityIDs: [String]?
    }

    // MARK: - Calendar

    struct CalendarExport: Codable {
        let system: CalendarSystemExport?
        let clocks: [ClockExport]
        let events: [EventExport]
        let eventTypes: [EventTypeExport]?
    }

    struct CalendarSystemExport: Codable {
        let epochName: String
        let startingYear: Int
        let months: [CalendarMonth]
        let weekDays: [WeekDay]
        let cycles: [CalendarCycle]
        let currentDate: CalendarDate?
    }

    struct ClockExport: Codable {
        let id: String
        let name: String
        let description: String
        let totalSegments: Int
        let filledSegments: Int
        let sortOrder: Int
        let segmentFills: [String]?
    }

    struct EventExport: Codable {
        let id: String
        let name: String
        let description: String
        let category: String
        let eventTypeID: String?
        let startDate: CalendarDate?
        let endDate: CalendarDate?
        let entityReferenceIDs: [String]
        let associatedClockID: String?
        let sortOrder: Int
    }

    struct EventTypeExport: Codable {
        let id: String
        let name: String
        let iconName: String
        let colorHex: String
        let sortOrder: Int
    }

    // MARK: - Export

    /// Export a campaign to a .quill bundle at the given directory URL.
    /// Returns the URL of the created .quill bundle.
    static func exportCampaign(_ campaign: Campaign, to directory: URL) throws -> URL {
        let bundleName = sanitizeFilename(campaign.name)
        let bundleURL = directory.appendingPathComponent("\(bundleName).\(bundleExtension)")

        let fm = FileManager.default

        // Remove existing bundle if present
        if fm.fileExists(atPath: bundleURL.path) {
            try fm.removeItem(at: bundleURL)
        }

        // Create bundle directory
        try fm.createDirectory(at: bundleURL, withIntermediateDirectories: true)

        // Create assets/ placeholder
        try fm.createDirectory(at: bundleURL.appendingPathComponent("assets"), withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        // 1. manifest.json
        let manifest = Manifest(
            version: 2,
            campaignID: campaign.id.uuidString,
            campaignName: campaign.name,
            campaignDescription: campaign.campaignDescription,
            createdAt: campaign.createdAt,
            exportedAt: Date(),
            entityCount: campaign.allEntityInstances.count,
            eventCount: campaign.allEvents.count
        )
        try encoder.encode(manifest).write(to: bundleURL.appendingPathComponent("manifest.json"))

        // 2. system.json
        let system = SystemDefinition(
            traitGroups: campaign.allTraitGroups.sorted(by: { $0.sortOrder < $1.sortOrder }).map { exportTraitGroup($0) },
            entityTypes: campaign.allEntityTypes.sorted(by: { $0.sortOrder < $1.sortOrder }).map { exportEntityType($0) },
            mechanics: campaign.allMechanics.sorted(by: { $0.sortOrder < $1.sortOrder }).map { exportMechanic($0) }
        )
        try encoder.encode(system).write(to: bundleURL.appendingPathComponent("system.json"))

        // 3. entities.json
        let entities = EntitiesExport(
            instances: campaign.allEntityInstances.map { exportEntityInstance($0) }
        )
        try encoder.encode(entities).write(to: bundleURL.appendingPathComponent("entities.json"))

        // 4. calendar.json
        let calendar = CalendarExport(
            system: campaign.calendarSystem.map { exportCalendarSystem($0) },
            clocks: campaign.allClocks.sorted(by: { $0.sortOrder < $1.sortOrder }).map { exportClock($0) },
            events: campaign.allEvents.sorted(by: { $0.sortOrder < $1.sortOrder }).map { exportEvent($0) },
            eventTypes: campaign.sortedEventTypes.map { exportEventType($0) }
        )
        try encoder.encode(calendar).write(to: bundleURL.appendingPathComponent("calendar.json"))

        return bundleURL
    }

    // MARK: - Import

    /// Import a campaign from a .quill bundle.
    /// Returns the imported Campaign object (not yet inserted into a context).
    @discardableResult
    static func importCampaign(from bundleURL: URL, modelContext: ModelContext) throws -> Campaign {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        // 1. Read manifest
        let manifestData = try Data(contentsOf: bundleURL.appendingPathComponent("manifest.json"))
        let manifest = try decoder.decode(Manifest.self, from: manifestData)

        // 2. Create campaign
        let campaign = Campaign(name: manifest.campaignName, description: manifest.campaignDescription)
        if let uuid = UUID(uuidString: manifest.campaignID) {
            campaign.id = uuid
        }
        campaign.createdAt = manifest.createdAt
        modelContext.insert(campaign)

        // 3. Read system definition
        let systemData = try Data(contentsOf: bundleURL.appendingPathComponent("system.json"))
        let system = try decoder.decode(SystemDefinition.self, from: systemData)
        importSystem(system, into: campaign, context: modelContext)

        // 4. Read entities
        let entitiesData = try Data(contentsOf: bundleURL.appendingPathComponent("entities.json"))
        let entities = try decoder.decode(EntitiesExport.self, from: entitiesData)
        importEntities(entities, into: campaign, context: modelContext)

        // 5. Read calendar
        let calendarData = try Data(contentsOf: bundleURL.appendingPathComponent("calendar.json"))
        let calendarExport = try decoder.decode(CalendarExport.self, from: calendarData)
        importCalendar(calendarExport, into: campaign, context: modelContext)

        return campaign
    }

    // MARK: - Export Helpers

    private static func exportTraitGroup(_ group: TraitGroup) -> TraitGroupExport {
        TraitGroupExport(
            id: group.id.uuidString,
            name: group.name,
            description: group.groupDescription,
            sortOrder: group.sortOrder,
            defaultVisibility: group.visibilityRaw,
            properties: group.sortedProperties.map { exportProperty($0) }
        )
    }

    private static func exportProperty(_ prop: PropertyDefinition) -> PropertyExport {
        PropertyExport(
            id: prop.id.uuidString,
            name: prop.name,
            description: prop.propertyDescription,
            type: prop.propertyTypeRaw,
            sortOrder: prop.sortOrder,
            visibility: prop.visibilityRaw,
            isDecimal: prop.propertyType == .number ? prop.isDecimal : nil,
            isTag: prop.propertyType == .text ? prop.isTag : nil,
            softMin: prop.softMin,
            softMax: prop.softMax,
            enumOptions: prop.enumOptions,
            trackSegments: prop.trackSegments,
            defaultDieType: prop.defaultDieTypeRaw,
            defaultDieQuantity: prop.defaultDieQuantity,
            allowedEntityTypeID: prop.allowedEntityTypeID?.uuidString,
            formula: prop.formula
        )
    }

    private static func exportEntityType(_ type: EntityType) -> EntityTypeExport {
        EntityTypeExport(
            id: type.id.uuidString,
            name: type.name,
            description: type.typeDescription,
            iconName: type.iconName,
            colorHex: type.colorHex,
            sortOrder: type.sortOrder,
            defaultVisibility: type.defaultVisibilityRaw,
            traitGroupIDs: type.traitGroupIDs.map(\.uuidString),
            inlineProperties: type.sortedInlineProperties.map { exportProperty($0) }
        )
    }

    private static func exportMechanic(_ mech: ResolutionMechanic) -> MechanicExport {
        MechanicExport(
            id: mech.id.uuidString,
            name: mech.name,
            procedureDescription: mech.procedureDescription,
            notes: mech.notes,
            sortOrder: mech.sortOrder,
            taggedPropertyIDs: mech.taggedPropertyIDs.map(\.uuidString)
        )
    }

    private static func exportEntityInstance(_ entity: EntityInstance) -> EntityInstanceExport {
        EntityInstanceExport(
            id: entity.id.uuidString,
            name: entity.name,
            description: entity.instanceDescription,
            entityTypeID: entity.entityType?.id.uuidString ?? "",
            isRetired: entity.isRetired,
            createdAt: entity.createdAt,
            modifiedAt: entity.modifiedAt,
            visibilityOverrides: entity.visibilityOverrides.isEmpty ? nil :
                Dictionary(uniqueKeysWithValues: entity.visibilityOverrides.map { ($0.key.uuidString, $0.value.rawValue) }),
            propertyValues: entity.allPropertyValues.compactMap { exportPropertyValue($0) }
        )
    }

    private static func exportPropertyValue(_ val: PropertyValue) -> PropertyValueExport? {
        guard let defID = val.propertyDefinition?.id else { return nil }
        let multiRefIDs = val.multiReferenceIDs
        return PropertyValueExport(
            propertyDefinitionID: defID.uuidString,
            numberValue: val.numberValue,
            textValue: val.textValue,
            boolValue: val.boolValue,
            dieType: val.dieTypeRaw,
            dieQuantity: val.dieQuantity,
            enumValue: val.enumValue,
            trackFilledSegments: val.trackFilledSegments,
            referenceEntityID: val.referenceEntityID?.uuidString,
            multiReferenceEntityIDs: multiRefIDs.isEmpty ? nil : multiRefIDs.map(\.uuidString)
        )
    }

    private static func exportCalendarSystem(_ cal: CalendarSystem) -> CalendarSystemExport {
        CalendarSystemExport(
            epochName: cal.epochName,
            startingYear: cal.startingYear,
            months: cal.months,
            weekDays: cal.weekDays,
            cycles: cal.cycles,
            currentDate: cal.currentDate
        )
    }

    private static func exportClock(_ clock: Clock) -> ClockExport {
        ClockExport(
            id: clock.id.uuidString,
            name: clock.name,
            description: clock.clockDescription,
            totalSegments: clock.totalSegments,
            filledSegments: clock.filledCount,
            sortOrder: clock.sortOrder,
            segmentFills: clock.segmentFills.map(\.rawValue)
        )
    }

    private static func exportEvent(_ event: CalendarEvent) -> EventExport {
        EventExport(
            id: event.id.uuidString,
            name: event.name,
            description: event.eventDescription,
            category: event.categoryRaw,
            eventTypeID: event.eventTypeID?.uuidString,
            startDate: event.startDate,
            endDate: event.endDate,
            entityReferenceIDs: event.entityReferenceIDs.map(\.uuidString),
            associatedClockID: event.associatedClockID?.uuidString,
            sortOrder: event.sortOrder
        )
    }

    private static func exportEventType(_ eventType: EventType) -> EventTypeExport {
        EventTypeExport(
            id: eventType.id.uuidString,
            name: eventType.name,
            iconName: eventType.iconName,
            colorHex: eventType.colorHex,
            sortOrder: eventType.sortOrder
        )
    }

    // MARK: - Import Helpers

    private static func importSystem(_ system: SystemDefinition, into campaign: Campaign, context: ModelContext) {
        // Trait groups
        for groupExport in system.traitGroups {
            let group = TraitGroup(
                name: groupExport.name,
                description: groupExport.description,
                visibility: Visibility(rawValue: groupExport.defaultVisibility) ?? .partyVisible,
                sortOrder: groupExport.sortOrder
            )
            if let uuid = UUID(uuidString: groupExport.id) { group.id = uuid }
            group.campaign = campaign
            context.insert(group)

            for propExport in groupExport.properties {
                let prop = importProperty(propExport)
                prop.traitGroup = group
                context.insert(prop)
            }
        }

        // Entity types
        for typeExport in system.entityTypes {
            let entityType = EntityType(
                name: typeExport.name,
                description: typeExport.description,
                iconName: typeExport.iconName,
                colorHex: typeExport.colorHex
            )
            if let uuid = UUID(uuidString: typeExport.id) { entityType.id = uuid }
            entityType.sortOrder = typeExport.sortOrder
            entityType.defaultVisibility = Visibility(rawValue: typeExport.defaultVisibility) ?? .partyVisible
            entityType.traitGroupIDs = typeExport.traitGroupIDs.compactMap { UUID(uuidString: $0) }
            entityType.campaign = campaign
            context.insert(entityType)

            for propExport in typeExport.inlineProperties {
                let prop = importProperty(propExport)
                prop.entityType = entityType
                context.insert(prop)
            }
        }

        // Mechanics
        for mechExport in system.mechanics {
            let mech = ResolutionMechanic(name: mechExport.name, description: mechExport.procedureDescription, notes: mechExport.notes)
            if let uuid = UUID(uuidString: mechExport.id) { mech.id = uuid }
            mech.sortOrder = mechExport.sortOrder
            mech.taggedPropertyIDs = mechExport.taggedPropertyIDs.compactMap { UUID(uuidString: $0) }
            mech.campaign = campaign
            context.insert(mech)
        }
    }

    private static func importProperty(_ export: PropertyExport) -> PropertyDefinition {
        let prop = PropertyDefinition(
            name: export.name,
            type: PropertyType(rawValue: export.type) ?? .text,
            description: export.description,
            sortOrder: export.sortOrder,
            visibility: Visibility(rawValue: export.visibility) ?? .partyVisible
        )
        if let uuid = UUID(uuidString: export.id) { prop.id = uuid }
        prop.isDecimal = export.isDecimal ?? false
        prop.isTag = export.isTag ?? false
        prop.softMin = export.softMin
        prop.softMax = export.softMax
        prop.enumOptions = export.enumOptions
        prop.trackSegments = export.trackSegments
        prop.defaultDieTypeRaw = export.defaultDieType
        prop.defaultDieQuantity = export.defaultDieQuantity
        prop.allowedEntityTypeID = export.allowedEntityTypeID.flatMap { UUID(uuidString: $0) }
        prop.formula = export.formula
        return prop
    }

    private static func importEntities(_ entities: EntitiesExport, into campaign: Campaign, context: ModelContext) {
        for instanceExport in entities.instances {
            let entity = EntityInstance(name: instanceExport.name, campaign: campaign)
            if let uuid = UUID(uuidString: instanceExport.id) { entity.id = uuid }
            entity.instanceDescription = instanceExport.description
            entity.isRetired = instanceExport.isRetired
            entity.createdAt = instanceExport.createdAt
            entity.modifiedAt = instanceExport.modifiedAt

            // Link entity type
            if let typeUUID = UUID(uuidString: instanceExport.entityTypeID) {
                entity.entityType = campaign.allEntityTypes.first { $0.id == typeUUID }
            }

            // Visibility overrides
            if let overrides = instanceExport.visibilityOverrides {
                var visMap: [UUID: Visibility] = [:]
                for (key, val) in overrides {
                    if let uuid = UUID(uuidString: key), let vis = Visibility(rawValue: val) {
                        visMap[uuid] = vis
                    }
                }
                entity.visibilityOverrides = visMap
            }

            context.insert(entity)

            // Property values
            for valExport in instanceExport.propertyValues {
                guard let defUUID = UUID(uuidString: valExport.propertyDefinitionID) else { continue }
                // Find the property definition
                let allDefs = campaign.allTraitGroups.flatMap { $0.allProperties }
                    + campaign.allEntityTypes.flatMap { $0.allInlineProperties }
                guard let def = allDefs.first(where: { $0.id == defUUID }) else { continue }

                let val = PropertyValue(propertyDefinition: def)
                val.entityInstance = entity
                val.numberValue = valExport.numberValue
                val.textValue = valExport.textValue
                val.boolValue = valExport.boolValue
                val.dieTypeRaw = valExport.dieType
                val.dieQuantity = valExport.dieQuantity
                val.enumValue = valExport.enumValue
                val.trackFilledSegments = valExport.trackFilledSegments
                val.referenceEntityID = valExport.referenceEntityID.flatMap { UUID(uuidString: $0) }
                if let multiRefIDs = valExport.multiReferenceEntityIDs {
                    val.multiReferenceIDs = multiRefIDs.compactMap { UUID(uuidString: $0) }
                }
                context.insert(val)
            }
        }
    }

    private static func importCalendar(_ calendarExport: CalendarExport, into campaign: Campaign, context: ModelContext) {
        // Calendar system
        if let sysExport = calendarExport.system {
            let cal = CalendarSystem(epochName: sysExport.epochName, startingYear: sysExport.startingYear)
            cal.months = sysExport.months
            cal.weekDays = sysExport.weekDays
            cal.cycles = sysExport.cycles
            cal.currentDate = sysExport.currentDate
            cal.campaign = campaign
            campaign.calendarSystem = cal
            context.insert(cal)
        }

        // Event types (import before events so events can reference them)
        if let eventTypeExports = calendarExport.eventTypes {
            for etExport in eventTypeExports {
                let et = EventType(
                    name: etExport.name,
                    iconName: etExport.iconName,
                    colorHex: etExport.colorHex,
                    sortOrder: etExport.sortOrder
                )
                if let uuid = UUID(uuidString: etExport.id) { et.id = uuid }
                et.campaign = campaign
                context.insert(et)
            }
        }

        // Clocks
        for clockExport in calendarExport.clocks {
            let clock = Clock(name: clockExport.name, segments: clockExport.totalSegments, description: clockExport.description)
            if let uuid = UUID(uuidString: clockExport.id) { clock.id = uuid }
            if let fillStrings = clockExport.segmentFills {
                clock.segmentFills = fillStrings.compactMap { SegmentFill(rawValue: $0) }
            } else {
                clock.segmentFills = Array(repeating: .success, count: clockExport.filledSegments)
            }
            clock.sortOrder = clockExport.sortOrder
            clock.campaign = campaign
            context.insert(clock)
        }

        // Events
        for eventExport in calendarExport.events {
            let event = CalendarEvent(
                name: eventExport.name,
                category: EventCategory(rawValue: eventExport.category) ?? .narrative,
                startDate: eventExport.startDate
            )
            if let uuid = UUID(uuidString: eventExport.id) { event.id = uuid }
            event.eventDescription = eventExport.description
            event.endDate = eventExport.endDate
            event.entityReferenceIDs = eventExport.entityReferenceIDs.compactMap { UUID(uuidString: $0) }
            event.associatedClockID = eventExport.associatedClockID.flatMap { UUID(uuidString: $0) }
            event.eventTypeID = eventExport.eventTypeID.flatMap { UUID(uuidString: $0) }
            event.sortOrder = eventExport.sortOrder
            event.campaign = campaign
            context.insert(event)
        }
    }

    // MARK: - Utility

    private static func sanitizeFilename(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-_ "))
        return name
            .unicodeScalars
            .filter { allowed.contains($0) }
            .map { Character($0) }
            .reduce("") { $0 + String($1) }
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
    }
}
