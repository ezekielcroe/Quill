import Foundation
import SwiftData
import SwiftUI

// MARK: - Trait Group

@Model
final class TraitGroup {
    var id: UUID = UUID()
    var name: String = ""
    var groupDescription: String = ""
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var audienceData: Data?

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \PropertyDefinition.traitGroup)
    var propertyDefinitions: [PropertyDefinition]?

    /// Attachment records to entity types (many-to-many with ordering).
    @Relationship(deleteRule: .cascade, inverse: \EntityTypeTraitLink.traitGroup)
    var entityTypeLinks: [EntityTypeTraitLink]?

    var defaultAudience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var allProperties: [PropertyDefinition] { propertyDefinitions ?? [] }
    var sortedProperties: [PropertyDefinition] {
        allProperties.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    init(name: String, description: String = "", audience: Audience = .party, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.groupDescription = description
        self.audienceData = audience.toData()
        self.sortOrder = sortOrder
    }
}

extension TraitGroup: Archivable {}

// MARK: - Entity Type ↔ Trait Group Link

/// Ordered many-to-many join. A join model (not a plain SwiftData
/// many-to-many) because attachment order matters for display, and because
/// deleting either side must remove the link without touching the other.
@Model
final class EntityTypeTraitLink {
    var id: UUID = UUID()
    var sortOrder: Int = 0

    var entityType: EntityType?
    var traitGroup: TraitGroup?

    init(entityType: EntityType? = nil, traitGroup: TraitGroup? = nil, sortOrder: Int = 0) {
        self.id = UUID()
        self.entityType = entityType
        self.traitGroup = traitGroup
        self.sortOrder = sortOrder
    }
}

// MARK: - Property Definition

@Model
final class PropertyDefinition {
    var id: UUID = UUID()
    var name: String = ""
    var propertyDescription: String = ""
    var propertyTypeRaw: String = PropertyType.text.rawValue
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var audienceData: Data?

    // Number configuration
    var softMin: Double?
    var softMax: Double?
    var isDecimal: Bool = false

    // Text configuration
    var isTag: Bool = false

    // Enum configuration
    var enumOptions: [String]?

    // Track configuration
    var trackSegments: Int?

    // Die configuration
    var defaultDieTypeRaw: String?
    var defaultDieQuantity: Int?

    // Reference configuration: constrain references to one entity type.
    @Relationship(deleteRule: .nullify, inverse: \EntityType.referencingDefinitions)
    var allowedEntityType: EntityType?

    /// Computed-property formula. References other properties by ID using
    /// {prop:UUID} tokens — rename-safe. FormulaEvaluator translates
    /// between this storage form and the {Name} form shown in editors.
    var formula: String?

    // Defaults
    var defaultStringValue: String?
    var defaultNumberValue: Double?
    var defaultBoolValue: Bool?

    // MARK: Relationships

    /// Exactly one of these is non-nil: owned by a trait group, or inline
    /// on an entity type.
    var traitGroup: TraitGroup?
    var entityType: EntityType?

    @Relationship(deleteRule: .cascade, inverse: \PropertyValue.propertyDefinition)
    var values: [PropertyValue]?

    /// Mechanics that tag this definition for their reference card
    /// (inverse declared on ResolutionMechanic.taggedProperties).
    var taggedByMechanics: [ResolutionMechanic]?

    // MARK: Computed

    var propertyType: PropertyType {
        get { PropertyType(rawValue: propertyTypeRaw) ?? .text }
        set { propertyTypeRaw = newValue.rawValue }
    }

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var defaultDieType: DieType? {
        get { defaultDieTypeRaw.flatMap { DieType(rawValue: $0) } }
        set { defaultDieTypeRaw = newValue?.rawValue }
    }

    /// Effective audience: the stricter of the property's own audience and
    /// its trait group's default. A gm-only property inside a party-visible
    /// group stays gm-only — closes the old serializer leak.
    func effectiveAudience(groupDefault: Audience?) -> Audience {
        let own = audience
        guard let groupDefault else { return own }
        if own.kind == .gmOnly || groupDefault.kind == .gmOnly { return .gmOnly }
        if own.kind == .players && groupDefault.kind == .players {
            return .only(own.playerIDs.intersection(groupDefault.playerIDs))
        }
        if own.kind == .players { return own }
        if groupDefault.kind == .players { return groupDefault }
        return .party
    }

    init(name: String, type: PropertyType, description: String = "",
         sortOrder: Int = 0, audience: Audience = .party) {
        self.id = UUID()
        self.name = name
        self.propertyTypeRaw = type.rawValue
        self.propertyDescription = description
        self.sortOrder = sortOrder
        self.audienceData = audience.toData()
    }
}

extension PropertyDefinition: Archivable {}

// MARK: - Property Value

@Model
final class PropertyValue {
    var id: UUID = UUID()

    var numberValue: Double?
    var textValue: String?
    var boolValue: Bool?
    var dieTypeRaw: String?
    var dieQuantity: Int?
    var enumValue: String?
    var trackFilledSegments: Int?

    /// Single-reference target: a real relationship. Deleting the target
    /// nullifies here instead of leaving a dangling UUID.
    @Relationship(deleteRule: .nullify, inverse: \EntityInstance.incomingSingleReferences)
    var referencedEntity: EntityInstance?

    /// Ordered multi-reference targets as join records.
    @Relationship(deleteRule: .cascade, inverse: \PropertyValueReference.propertyValue)
    var references: [PropertyValueReference]?

    var propertyDefinition: PropertyDefinition?
    var entityInstance: EntityInstance?

    // MARK: Computed

    var dieType: DieType? {
        get { dieTypeRaw.flatMap { DieType(rawValue: $0) } }
        set { dieTypeRaw = newValue?.rawValue }
    }

    var orderedReferences: [PropertyValueReference] {
        (references ?? []).sorted { $0.sortOrder < $1.sortOrder }
    }

    var referencedEntities: [EntityInstance] {
        orderedReferences.compactMap(\.entity)
    }

    var hasValue: Bool {
        guard let def = propertyDefinition else { return false }
        switch def.propertyType {
        case .number: return numberValue != nil
        case .text: return !(textValue ?? "").isEmpty
        case .boolean: return boolValue != nil
        case .dieValue: return dieTypeRaw != nil
        case .enumeration: return enumValue != nil
        case .track: return trackFilledSegments != nil
        case .reference: return referencedEntity != nil
        case .multiReference: return !(references ?? []).isEmpty
        case .computed: return false
        }
    }

    var displayString: String {
        guard let def = propertyDefinition else { return "—" }
        switch def.propertyType {
        case .number:
            guard let n = numberValue else { return "—" }
            return def.isDecimal ? String(format: "%.1f", n) : String(Int(n))
        case .text:
            return textValue?.isEmpty == false ? textValue! : "—"
        case .boolean:
            guard let b = boolValue else { return "—" }
            return b ? "Yes" : "No"
        case .dieValue:
            guard let die = dieType else { return "—" }
            let qty = dieQuantity ?? 1
            return qty > 1 ? "\(qty)\(die.rawValue)" : die.rawValue
        case .enumeration:
            return enumValue ?? "—"
        case .track:
            guard let filled = trackFilledSegments, let total = def.trackSegments else { return "—" }
            return "\(filled)/\(total)"
        case .reference:
            return referencedEntity?.name ?? "—"
        case .multiReference:
            let names = referencedEntities.map(\.name)
            return names.isEmpty ? "—" : names.joined(separator: ", ")
        case .computed:
            return "—"
        }
    }

    // MARK: Multi-reference management

    func addReference(_ entity: EntityInstance) {
        guard !referencedEntities.contains(where: { $0.id == entity.id }) else { return }
        let nextOrder = (orderedReferences.last?.sortOrder ?? -1) + 1
        let ref = PropertyValueReference(propertyValue: self, entity: entity, sortOrder: nextOrder)
        if references == nil { references = [] }
        references?.append(ref)
    }

    func removeReference(to entity: EntityInstance) {
        references?.removeAll { $0.entity?.id == entity.id }
    }

    func moveReferences(from source: IndexSet, to destination: Int) {
        var ordered = orderedReferences
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, ref) in ordered.enumerated() { ref.sortOrder = index }
    }

    init(propertyDefinition: PropertyDefinition? = nil) {
        self.id = UUID()
        self.propertyDefinition = propertyDefinition
    }
}

// MARK: - Property Value Reference (multi-reference join)

@Model
final class PropertyValueReference {
    var id: UUID = UUID()
    var sortOrder: Int = 0

    var propertyValue: PropertyValue?

    @Relationship(deleteRule: .nullify, inverse: \EntityInstance.incomingPropertyReferences)
    var entity: EntityInstance?

    init(propertyValue: PropertyValue? = nil, entity: EntityInstance? = nil, sortOrder: Int = 0) {
        self.id = UUID()
        self.propertyValue = propertyValue
        self.entity = entity
        self.sortOrder = sortOrder
    }
}
