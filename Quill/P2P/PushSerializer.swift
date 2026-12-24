import Foundation

// MARK: - Push Serializer

/// Builds what one player may see. Everything is filtered before it is
/// encoded, so hidden items leave no trace in the result: no names, no
/// setup text, and no empty sections.
@MainActor
enum PushSerializer {

    /// Build the payload for a specific roster player.
    static func serialize(campaign: Campaign, for playerID: UUID) throws -> Data {
        let p: UUID? = playerID

        // MARK: What this player can see

        let visibleThreads = campaign.allThreads.filter {
            !$0.isArchived && $0.audience.includes(player: p)
        }
        let visibleThreadIDs = Set(visibleThreads.map(\.id))

        let visibleEvents = campaign.allEvents.filter {
            !$0.isArchived && $0.audience.includes(player: p)
        }
        let visibleEventIDs = Set(visibleEvents.map(\.id))

        let visibleEntities = campaign.allEntityInstances.filter { entity in
            guard !entity.isArchived, let type = entity.entityType, !type.isArchived else { return false }
            return entity.audience.includes(player: p)
        }
        let visibleEntityIDs = Set(visibleEntities.map(\.id))

        // A clock can be shared while its thread stays hidden. It then ships
        // without the thread's ID.
        let visibleClocks = campaign.allClocks.filter {
            !$0.isArchived && $0.audience.includes(player: p)
        }

        let entityNames = Dictionary(visibleEntities.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        func text(_ source: String) -> String {
            RichTextLinks.plainText(source) { entityNames[$0] }
        }

        // MARK: Entities, then the setup they use

        let entityPayloads = visibleEntities.map {
            serializeEntity($0, player: playerID, visibleEntityIDs: visibleEntityIDs, text: text)
        }
        let shippedPropertyIDs = Set(entityPayloads.flatMap(\.values).map(\.propertyDefinitionID))
        func shippedDefinitions(_ definitions: [PropertyDefinition]) -> [PayloadV2.PropertyDefinitionPayload] {
            definitions.filter { shippedPropertyIDs.contains($0.id.uuidString) }.map(definitionPayload)
        }

        let traitGroupPayloads: [PayloadV2.TraitGroupPayload] = campaign.allTraitGroups.compactMap { group in
            let properties = shippedDefinitions(group.sortedProperties)
            guard !group.isArchived, !properties.isEmpty else { return nil }
            return PayloadV2.TraitGroupPayload(id: group.id.uuidString, name: group.name,
                                               sortOrder: group.sortOrder, properties: properties)
        }
        let shippedGroupIDs = Set(traitGroupPayloads.map(\.id))

        let usedTypeIDs = Set(entityPayloads.map(\.entityTypeID))
        let entityTypePayloads: [PayloadV2.EntityTypePayload] = campaign.allEntityTypes
            .filter { usedTypeIDs.contains($0.id.uuidString) }
            .map { type in
                PayloadV2.EntityTypePayload(
                    id: type.id.uuidString,
                    name: type.name,
                    iconName: type.iconName,
                    colorHex: type.colorHex,
                    sortOrder: type.sortOrder,
                    traitGroupIDs: type.orderedTraitGroups
                        .map(\.id.uuidString)
                        .filter { shippedGroupIDs.contains($0) },
                    inlineProperties: shippedDefinitions(type.sortedInlineProperties)
                )
            }

        let usedEventTypeIDs = Set(visibleEvents.compactMap { $0.eventType?.id })

        // MARK: Handouts

        let handoutPayloads: [PayloadV2.HandoutPayload] = campaign.allHandouts
            .filter { !$0.isArchived && $0.audience.includes(player: p) }
            .map { handout in
                func visible(_ id: UUID?, in ids: Set<UUID>) -> String? {
                    id.flatMap { ids.contains($0) ? $0.uuidString : nil }
                }
                return PayloadV2.HandoutPayload(
                    id: handout.id.uuidString,
                    name: handout.name,
                    text: text(handout.text),
                    hasImage: handout.imageData != nil,
                    modifiedAt: handout.modifiedAt,
                    entityID: visible(handout.entity?.id, in: visibleEntityIDs),
                    threadID: visible(handout.thread?.id, in: visibleThreadIDs),
                    eventID: visible(handout.event?.id, in: visibleEventIDs)
                )
            }

        // MARK: Links (both endpoints must be visible)

        let eventEntityLinks: [PayloadV2.EventEntityLinkPayload] = visibleEvents.flatMap { event in
            (event.entityLinks ?? []).compactMap { link in
                guard let entityID = link.entity?.id, visibleEntityIDs.contains(entityID) else { return nil }
                return PayloadV2.EventEntityLinkPayload(
                    eventID: event.id.uuidString,
                    entityID: entityID.uuidString,
                    role: link.roleRaw,
                    sortOrder: link.sortOrder
                )
            }
        }

        let eventThreadLinks: [PayloadV2.EventThreadLinkPayload] = visibleEvents.flatMap { event in
            (event.threadLinks ?? []).compactMap { link in
                guard let threadID = link.thread?.id, visibleThreadIDs.contains(threadID) else { return nil }
                return PayloadV2.EventThreadLinkPayload(
                    eventID: event.id.uuidString,
                    threadID: threadID.uuidString,
                    note: link.note
                )
            }
        }

        let threadEntityLinks: [PayloadV2.ThreadEntityLinkPayload] = visibleThreads.flatMap { thread in
            (thread.entityLinks ?? []).compactMap { link in
                guard let entityID = link.entity?.id, visibleEntityIDs.contains(entityID) else { return nil }
                return PayloadV2.ThreadEntityLinkPayload(
                    threadID: thread.id.uuidString,
                    entityID: entityID.uuidString,
                    role: link.roleRaw,
                    sortOrder: link.sortOrder
                )
            }
        }

        // MARK: Images (manifest of hashes the recipient may see)

        var visibleHashes: [String: PayloadV2.ImageManifestEntry] = [:]
        func admitImages(_ attachments: [ImageAttachment]?) {
            for attachment in attachments ?? [] {
                guard let asset = attachment.asset else { continue }
                visibleHashes[asset.contentHash] = PayloadV2.ImageManifestEntry(
                    contentHash: asset.contentHash,
                    pixelWidth: asset.pixelWidth,
                    pixelHeight: asset.pixelHeight
                )
            }
        }
        visibleEntities.forEach { admitImages($0.imageAttachments) }
        visibleEvents.forEach { admitImages($0.imageAttachments) }
        visibleThreads.forEach { admitImages($0.imageAttachments) }

        // MARK: Envelope

        let push = PayloadV2.Push(
            campaignID: campaign.id.uuidString,
            campaignName: campaign.name,
            pushDate: Date(),
            recipientPlayerID: playerID.uuidString,
            calendar: campaign.calendarSystem.map { cal in
                PayloadV2.CalendarPayload(
                    epochName: cal.epochName,
                    startingYear: cal.startingYear,
                    structureVersion: cal.structureVersion,
                    months: cal.months,
                    weekDays: cal.weekDays,
                    cycles: cal.cycles,
                    currentEpochDay: cal.isDateShared ? cal.currentEpochDay : nil
                )
            },
            eventTypes: campaign.allEventTypes
                .filter { usedEventTypeIDs.contains($0.id) }
                .map { et in
                    PayloadV2.EventTypePayload(
                        id: et.id.uuidString, name: et.name, iconName: et.iconName,
                        colorHex: et.colorHex, sortOrder: et.sortOrder, seedKey: et.seedKey
                    )
                },
            traitGroups: traitGroupPayloads,
            entityTypes: entityTypePayloads,
            entities: entityPayloads,
            threads: visibleThreads.map { thread in
                PayloadV2.ThreadPayload(
                    id: thread.id.uuidString,
                    name: thread.name,
                    description: text(thread.threadDescription),
                    status: thread.statusRaw,
                    sortOrder: thread.sortOrder,
                    modifiedAt: thread.modifiedAt,
                    imageHashes: orderedVisibleHashes(thread.imageAttachments)
                )
            },
            clocks: visibleClocks.map { clock in
                PayloadV2.ClockPayload(
                    id: clock.id.uuidString,
                    name: clock.name,
                    description: text(clock.clockDescription),
                    totalSegments: clock.totalSegments,
                    sortOrder: clock.sortOrder,
                    threadID: clock.thread.flatMap {
                        visibleThreadIDs.contains($0.id) ? $0.id.uuidString : nil
                    },
                    fills: clock.segmentFills.map(\.rawValue)
                )
            },
            events: visibleEvents.map { event in
                PayloadV2.EventPayload(
                    id: event.id.uuidString,
                    name: event.name,
                    description: text(event.eventDescription),
                    eventTypeID: event.eventType?.id.uuidString,
                    startEpochDay: event.startEpochDay,
                    endEpochDay: event.endEpochDay,
                    sortOrder: event.sortOrder,
                    modifiedAt: event.modifiedAt,
                    imageHashes: orderedVisibleHashes(event.imageAttachments)
                )
            },
            mechanics: campaign.allMechanics
                .filter { !$0.isArchived && $0.audience.includes(player: p) }
                .map { mech in
                    PayloadV2.MechanicPayload(
                        id: mech.id.uuidString, name: mech.name,
                        procedureDescription: text(mech.procedureDescription),
                        notes: text(mech.notes), sortOrder: mech.sortOrder
                    )
                },
            handouts: handoutPayloads,
            eventEntityLinks: eventEntityLinks,
            eventThreadLinks: eventThreadLinks,
            threadEntityLinks: threadEntityLinks,
            imageManifest: Array(visibleHashes.values).sorted { $0.contentHash < $1.contentHash }
        )

        return try PayloadV2.encode(push)
    }

    // MARK: - Helpers

    private static func definitionPayload(_ def: PropertyDefinition) -> PayloadV2.PropertyDefinitionPayload {
        PayloadV2.PropertyDefinitionPayload(
            id: def.id.uuidString,
            name: def.name,
            type: def.propertyTypeRaw,
            sortOrder: def.sortOrder,
            isDecimal: def.isDecimal,
            trackSegments: def.trackSegments,
            isTag: def.isTag
        )
    }

    private static func serializeEntity(
        _ entity: EntityInstance,
        player: UUID,
        visibleEntityIDs: Set<UUID>,
        text: (String) -> String
    ) -> PayloadV2.EntityPayload {
        let sections = (entity.entityType?.orderedTraitGroups ?? [])
            .filter { entity.sectionAudience(for: $0).includes(player: player) }
        let definitions = sections.flatMap(\.sortedProperties) + (entity.entityType?.sortedInlineProperties ?? [])

        return PayloadV2.EntityPayload(
            id: entity.id.uuidString,
            name: entity.name,
            description: text(entity.instanceDescription),
            entityTypeID: entity.entityType?.id.uuidString ?? "",
            isRetired: entity.isRetired,
            modifiedAt: entity.modifiedAt,
            values: definitions
                .filter { $0.audience.includes(player: player) }
                .map { valuePayload(for: $0, on: entity, visibleEntityIDs: visibleEntityIDs, text: text) },
            imageHashes: orderedVisibleHashes(entity.imageAttachments)
        )
    }

    private static func valuePayload(
        for def: PropertyDefinition,
        on entity: EntityInstance,
        visibleEntityIDs: Set<UUID>,
        text: (String) -> String
    ) -> PayloadV2.PropertyValuePayload {
        // Computed: evaluate GM-side; formulas can cite gm-only inputs.
        if def.propertyType == .computed {
            let result: Double? = def.formula.flatMap {
                if case .success(let v) = FormulaEvaluator.evaluate(formula: $0, entity: entity) { return v }
                return nil
            }
            return PayloadV2.PropertyValuePayload(
                propertyDefinitionID: def.id.uuidString,
                numberValue: nil, textValue: nil, boolValue: nil,
                dieType: nil, dieQuantity: nil, enumValue: nil,
                trackFilledSegments: nil,
                referencedEntityID: nil, referencedEntityName: nil,
                multiReferences: nil, computedResult: result
            )
        }

        let value = entity.value(for: def)

        // Reference targets: strip IDs of entities hidden from this
        // recipient, keep the snapshot name only if the target is visible.
        var refID: String?
        var refName: String?
        if let target = value?.referencedEntity, visibleEntityIDs.contains(target.id) {
            refID = target.id.uuidString
            refName = target.name
        }

        var multiRefs: [PayloadV2.ReferenceSnapshot]?
        if let value, !value.orderedReferences.isEmpty {
            let visible = value.referencedEntities.filter { visibleEntityIDs.contains($0.id) }
            if !visible.isEmpty {
                multiRefs = visible.map {
                    PayloadV2.ReferenceSnapshot(entityID: $0.id.uuidString, entityName: $0.name)
                }
            }
        }

        return PayloadV2.PropertyValuePayload(
            propertyDefinitionID: def.id.uuidString,
            numberValue: value?.numberValue,
            textValue: value?.textValue.map(text),
            boolValue: value?.boolValue,
            dieType: value?.dieTypeRaw,
            dieQuantity: value?.dieQuantity,
            enumValue: value?.enumValue,
            trackFilledSegments: value?.trackFilledSegments,
            referencedEntityID: refID,
            referencedEntityName: refName,
            multiReferences: multiRefs,
            computedResult: nil
        )
    }

    private static func orderedVisibleHashes(_ attachments: [ImageAttachment]?) -> [String] {
        (attachments ?? [])
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { $0.asset?.contentHash }
    }
}
