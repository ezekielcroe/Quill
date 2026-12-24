import Foundation
import SwiftData

// MARK: - Entity Type

@Model
final class EntityType {
    var id: UUID = UUID()
    var name: String = ""
    var typeDescription: String = ""
    var iconName: String = "folder"
    var colorHex: String = "#6B7280"
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var seedKey: String?

    var campaign: Campaign?

    /// Ordered trait group attachments (join records).
    @Relationship(deleteRule: .cascade, inverse: \EntityTypeTraitLink.entityType)
    var traitLinks: [EntityTypeTraitLink]?

    /// Type-specific inline properties.
    @Relationship(deleteRule: .cascade, inverse: \PropertyDefinition.entityType)
    var inlineProperties: [PropertyDefinition]?

    @Relationship(deleteRule: .cascade, inverse: \EntityInstance.entityType)
    var instances: [EntityInstance]?

    /// Reference-type definitions constrained to this type
    /// (inverse of PropertyDefinition.allowedEntityType).
    var referencingDefinitions: [PropertyDefinition]?

    // MARK: Computed

    var orderedTraitGroups: [TraitGroup] {
        (traitLinks ?? [])
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap(\.traitGroup)
            .filter { !$0.isArchived }
    }

    var allInstances: [EntityInstance] { instances ?? [] }

    var sortedInlineProperties: [PropertyDefinition] {
        (inlineProperties ?? []).filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// All property definitions in display order: trait groups first, inline last.
    var allPropertyDefinitions: [PropertyDefinition] {
        orderedTraitGroups.flatMap(\.sortedProperties) + sortedInlineProperties
    }

    // MARK: Trait group attachment

    func attach(_ group: TraitGroup) {
        guard !(traitLinks ?? []).contains(where: { $0.traitGroup?.id == group.id }) else { return }
        let nextOrder = ((traitLinks ?? []).map(\.sortOrder).max() ?? -1) + 1
        let link = EntityTypeTraitLink(entityType: self, traitGroup: group, sortOrder: nextOrder)
        if traitLinks == nil { traitLinks = [] }
        traitLinks?.append(link)
    }

    func detach(_ group: TraitGroup) {
        traitLinks?.removeAll { $0.traitGroup?.id == group.id }
    }

    init(name: String, description: String = "", iconName: String = "folder", colorHex: String = "#6B7280") {
        self.id = UUID()
        self.name = name
        self.typeDescription = description
        self.iconName = iconName
        self.colorHex = colorHex
    }
}

extension EntityType: Archivable {}

// MARK: - Entity Instance

@Model
final class EntityInstance {
    var id: UUID = UUID()
    var name: String = ""
    /// Rich text with [[entity:UUID|alias]] link tokens — see RichTextLinks.
    var instanceDescription: String = ""
    /// Never sent to players, whoever the entity is shared with.
    var gmNotes: String = ""
    var isRetired: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    var audienceData: Data?

    /// Sections with their own visibility on this entity:
    /// [traitGroupID: Audience], JSON-encoded. Others use the group's.
    var audienceOverridesData: Data?

    var campaign: Campaign?
    var entityType: EntityType?

    @Relationship(deleteRule: .cascade, inverse: \PropertyValue.entityInstance)
    var propertyValues: [PropertyValue]?

    // Backlink sides of cross-library attachments. The link records
    // cascade from their other parent; these arrays exist so deleting an
    // entity removes its links, and so backlinks are one property access
    // instead of a campaign-wide scan.
    @Relationship(deleteRule: .cascade, inverse: \EventEntityLink.entity)
    var eventLinks: [EventEntityLink]?

    @Relationship(deleteRule: .cascade, inverse: \ThreadEntityLink.entity)
    var threadLinks: [ThreadEntityLink]?

    @Relationship(deleteRule: .cascade, inverse: \ImageAttachment.entity)
    var imageAttachments: [ImageAttachment]?

    /// Handouts outlive the entity they were attached to.
    @Relationship(deleteRule: .nullify, inverse: \Handout.entity)
    var handouts: [Handout]?

    /// Multi-reference property values pointing at this entity (inverse
    /// side; nullified on delete so referencing sheets show "—").
    var incomingPropertyReferences: [PropertyValueReference]?

    /// Single-reference property values pointing at this entity
    /// (inverse of PropertyValue.referencedEntity).
    var incomingSingleReferences: [PropertyValue]?

    // MARK: Computed

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var audienceOverrides: [UUID: Audience] {
        get {
            guard let data = audienceOverridesData,
                  let dict = try? JSONDecoder().decode([String: Audience].self, from: data) else { return [:] }
            return dict.reduce(into: [:]) { result, pair in
                if let uuid = UUID(uuidString: pair.key) { result[uuid] = pair.value }
            }
        }
        set {
            let dict = Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.uuidString, $0.value) })
            audienceOverridesData = try? JSONEncoder().encode(dict)
        }
    }

    /// Who can see a section, as long as they can also see the entity.
    func sectionAudience(for traitGroup: TraitGroup) -> Audience {
        let overrides = audienceOverrides
        // Settings that exist but can't be read might have hidden this section.
        if overrides.isEmpty, let data = audienceOverridesData, data != Data("{}".utf8) { return .gmOnly }
        return overrides[traitGroup.id] ?? traitGroup.audience
    }

    var linkedEvents: [CalendarEvent] {
        (eventLinks ?? []).compactMap(\.event)
    }

    var linkedThreads: [StoryThread] {
        (threadLinks ?? []).compactMap(\.thread)
    }

    var portrait: ImageAsset? {
        (imageAttachments ?? []).sorted { $0.sortOrder < $1.sortOrder }.first?.asset
    }

    // MARK: Value access

    func value(for definition: PropertyDefinition) -> PropertyValue? {
        (propertyValues ?? []).first { $0.propertyDefinition?.id == definition.id }
    }

    func getOrCreateValue(for definition: PropertyDefinition) -> PropertyValue {
        if let existing = value(for: definition) { return existing }
        let newValue = PropertyValue(propertyDefinition: definition)
        newValue.entityInstance = self
        if propertyValues == nil { propertyValues = [] }
        propertyValues?.append(newValue)
        return newValue
    }

    func retire() { isRetired = true; touch() }
    func unretire() { isRetired = false; touch() }
    func touch() { modifiedAt = Date() }

    init(name: String, entityType: EntityType? = nil, campaign: Campaign? = nil) {
        self.id = UUID()
        self.name = name
        self.entityType = entityType
        self.campaign = campaign
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension EntityInstance: Archivable {}

// MARK: - Image Asset

/// Shared image storage. One asset can attach to many records; bytes live
/// in external storage (CloudKit maps this to CKAsset). Images are
/// downscaled and thumbnailed at import — see ImageIngestService (phase 2).
@Model
final class ImageAsset {
    var id: UUID = UUID()
    /// SHA-256 of the full-size bytes. P2P transfers negotiate by hash.
    var contentHash: String = ""
    var createdAt: Date = Date()
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0

    @Attribute(.externalStorage)
    var fullData: Data?

    /// Small thumbnail rendered at import; lists and player views use this.
    var thumbnailData: Data?

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \ImageAttachment.asset)
    var attachments: [ImageAttachment]?

    init(contentHash: String, fullData: Data?, thumbnailData: Data?, width: Int, height: Int) {
        self.id = UUID()
        self.contentHash = contentHash
        self.fullData = fullData
        self.thumbnailData = thumbnailData
        self.pixelWidth = width
        self.pixelHeight = height
        self.createdAt = Date()
    }
}

// MARK: - Image Attachment

/// Join record binding an asset to exactly one owner (entity, event, or
/// thread). Audience is inherited from the owner; the P2P layer filters
/// both attachments and the hash manifest per recipient, so a hidden
/// entity's portrait leaks neither bytes nor existence.
@Model
final class ImageAttachment {
    var id: UUID = UUID()
    var sortOrder: Int = 0
    var caption: String = ""

    var asset: ImageAsset?
    var entity: EntityInstance?
    var event: CalendarEvent?
    var thread: StoryThread?

    init(asset: ImageAsset? = nil, sortOrder: Int = 0, caption: String = "") {
        self.id = UUID()
        self.asset = asset
        self.sortOrder = sortOrder
        self.caption = caption
    }
}
