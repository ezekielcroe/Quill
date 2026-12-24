import Foundation

// MARK: - Push Serializer

/// Serializes a campaign for one recipient. Every record and every link is
/// filtered by that player's audience memberships before anything is
/// encoded, so a payload physically cannot contain hidden data — including
/// image hashes, whose presence alone would reveal existence.
@MainActor
enum PushSerializer {

    /// Build the payload for a specific roster player.
    static func serialize(campaign: Campaign, for playerID: UUID) throws -> Data {
        let p: UUID? = playerID

        // MARK: Visible record sets (computed once, reused for link filtering)

        let visibleThreads = campaign.allThreads.filter {
            !$0.isArchived && $0.audience.includes(player: p)
        }
        let visibleThreadIDs = Set(visibleThreads.map(\.id))

        let visibleEvents = campaign.allEvents.filter {
            !$0.isArchived && $0.audience.includes(player: p)
        }
        let visibleEventIDs = Set(visibleEvents.map(\.id))

        // An entity ships when its type's default audience admits the
        // player; per-instance trait overrides then filter its contents.
        let visibleEntities = campaign.allEntityInstances.filter { entity in
            guard !entity.isArchived else { return false }
            guard let type = entity.entityType, !type.isArchived else { return false }
            return type.defaultAudience.includes(player: p)
        }
        let visibleEntityIDs = Set(visibleEntities.map(\.id))

        let visibleClocks = campaign.allClocks.filter { clock in
            guard !clock.isArchived, clock.audience.includes(player: p) else { return false }
            // A clock owned by a hidden thread still ships if its own
            // audience admits the player — but with threadID stripped.
            return true
        }

        // MARK: Schema (trait groups / properties the player may ever see)

        let traitGroupPayloads: [PayloadV2.TraitGroupPayload] = campaign.allTraitGroups
            .filter { !$0.isArchived }
            .compactMap { group in
                let groupAudience = group.defaultAudience
                let visibleProps = group.sortedProperties.filter {
                    $0.effectiveAudience(groupDefault: groupAudience).includes(player: p)
                }
                guard !visibleProps.isEmpty else { return nil }
                return PayloadV2.TraitGroupPayload(
                    id: group.id.uuidString,
                    name: group.name,
                    groupDescription: group.groupDescription,
                    sortOrder: group.sortOrder,
                    properties: visibleProps.map(definitionPayload)
                )
            }
        let shippedGroupIDs = Set(traitGroupPayloads.map(\.id))

        let entityTypePayloads: [PayloadV2.EntityTypePayload] = campaign.allEntityTypes
            .filter { !$0.isArchived && $0.defaultAudience.includes(player: p) }
            .map { type in
                PayloadV2.EntityTypePayload(
                    id: type.id.uuidString,
                    name: type.name,
                    typeDescription: type.typeDescription,
                    iconName: type.iconName,
                    colorHex: type.colorHex,
                    sortOrder: type.sortOrder,
                    traitGroupIDs: type.orderedTraitGroups
                        .map(\.id.uuidString)
                        .filter { shippedGroupIDs.contains($0) },
                    inlineProperties: type.sortedInlineProperties
                        .filter { $0.audience.includes(player: p) }
                        .map(definitionPayload)
                )
            }

        // MARK: Entities

        let nameResolver: (UUID) -> String? = { id in
            visibleEntityIDs.contains(id)
                ? campaign.allEntityInstances.first { $0.id == id }?.name
                : nil
        }

        let entityPayloads: [PayloadV2.EntityPayload] = visibleEntities.map { entity in
            serializeEntity(entity, player: p, visibleEntityIDs: visibleEntityIDs, resolveName: nameResolver)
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
            campaignDescription: campaign.campaignDescription,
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
                    currentEpochDay: cal.currentEpochDay
                )
            },
            eventTypes: campaign.allEventTypes
                .filter { !$0.isArchived }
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
                    description: RichTextLinks.plainText(thread.threadDescription, resolveName: nameResolver),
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
                    description: clock.clockDescription,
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
                    description: RichTextLinks.plainText(event.eventDescription, resolveName: nameResolver),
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
                        procedureDescription: mech.procedureDescription,
                        notes: mech.notes, sortOrder: mech.sortOrder
                    )
                },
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
            propertyDescription: def.propertyDescription,
            type: def.propertyTypeRaw,
            sortOrder: def.sortOrder,
            isDecimal: def.isDecimal,
            enumOptions: def.enumOptions,
            trackSegments: def.trackSegments,
            isTag: def.isTag
        )
    }

    private static func serializeEntity(
        _ entity: EntityInstance,
        player: UUID?,
        visibleEntityIDs: Set<UUID>,
        resolveName: (UUID) -> String?
    ) -> PayloadV2.EntityPayload {
        var valuePayloads: [PayloadV2.PropertyValuePayload] = []

        if let entityType = entity.entityType {
            // Trait group properties, filtered by per-instance override
            // then per-property effective audience.
            for group in entityType.orderedTraitGroups {
                let instanceAudience = entity.effectiveAudience(for: group)
                guard instanceAudience.includes(player: player) else { continue }
                for def in group.sortedProperties {
                    let effective = def.effectiveAudience(groupDefault: instanceAudience)
                    guard effective.includes(player: player) else { continue }
                    valuePayloads.append(valuePayload(for: def, on: entity,
                                                      visibleEntityIDs: visibleEntityIDs))
                }
            }
            // Inline properties.
            for def in entityType.sortedInlineProperties
            where def.audience.includes(player: player) {
                valuePayloads.append(valuePayload(for: def, on: entity,
                                                  visibleEntityIDs: visibleEntityIDs))
            }
        }

        return PayloadV2.EntityPayload(
            id: entity.id.uuidString,
            name: entity.name,
            description: RichTextLinks.plainText(entity.instanceDescription, resolveName: resolveName),
            entityTypeID: entity.entityType?.id.uuidString ?? "",
            isRetired: entity.isRetired,
            modifiedAt: entity.modifiedAt,
            values: valuePayloads,
            imageHashes: orderedVisibleHashes(entity.imageAttachments)
        )
    }

    private static func valuePayload(
        for def: PropertyDefinition,
        on entity: EntityInstance,
        visibleEntityIDs: Set<UUID>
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
            textValue: value?.textValue,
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
