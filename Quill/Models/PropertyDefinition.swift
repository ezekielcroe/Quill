import Foundation
import SwiftData

/// Defines a single property within a trait group. Each property has a type
/// and optional configuration (bounds, options, defaults).
@Model
final class PropertyDefinition {
    var id: UUID = UUID()
    var name: String = ""
    var propertyDescription: String = ""
    var propertyTypeRaw: String = PropertyType.text.rawValue
    var sortOrder: Int = 0
    var visibilityRaw: String = Visibility.partyVisible.rawValue

    // MARK: - Number configuration
    var softMin: Double?
    var softMax: Double?
    var isDecimal: Bool = false

    // MARK: - Text configuration
    /// When true, this text property has mechanical significance (Fate aspects, BitD abilities).
    var isTag: Bool = false

    // MARK: - Enum configuration
    /// The list of selectable options for enum-type properties.
    var enumOptions: [String]?

    // MARK: - Track configuration
    /// Number of segments for track-type properties.
    var trackSegments: Int?

    // MARK: - Die Value configuration
    var defaultDieTypeRaw: String?
    var defaultDieQuantity: Int?

    // MARK: - Reference / Multi-Reference configuration
    /// Optional constraint: only allow references to entities of this type.
    /// When nil, any entity in the campaign can be referenced.
    var allowedEntityTypeID: UUID?

    // MARK: - Computed configuration
    /// The formula expression for computed properties.
    /// References other properties by name using {PropertyName} syntax.
    /// e.g. "floor(({Strength} - 10) / 2)"
    var formula: String?

    // MARK: - Default values
    var defaultStringValue: String?
    var defaultNumberValue: Double?
    var defaultBoolValue: Bool?

    // MARK: - Relationships

    /// The trait group this property belongs to (nil if inline on an entity type).
    var traitGroup: TraitGroup?

    /// The entity type this property belongs to as an inline property.
    var entityType: EntityType?

    @Relationship(deleteRule: .cascade, inverse: \PropertyValue.propertyDefinition)
    var values: [PropertyValue]?

    // MARK: - Computed

    var propertyType: PropertyType {
        get { PropertyType(rawValue: propertyTypeRaw) ?? .text }
        set { propertyTypeRaw = newValue.rawValue }
    }

    var visibility: Visibility {
        get { Visibility(rawValue: visibilityRaw) ?? .partyVisible }
        set { visibilityRaw = newValue.rawValue }
    }

    var defaultDieType: DieType? {
        get { defaultDieTypeRaw.flatMap { DieType(rawValue: $0) } }
        set { defaultDieTypeRaw = newValue?.rawValue }
    }

    // MARK: - Init

    init(
        name: String,
        type: PropertyType,
        description: String = "",
        sortOrder: Int = 0,
        visibility: Visibility = .partyVisible
    ) {
        self.id = UUID()
        self.name = name
        self.propertyTypeRaw = type.rawValue
        self.propertyDescription = description
        self.sortOrder = sortOrder
        self.visibilityRaw = visibility.rawValue
    }
}


