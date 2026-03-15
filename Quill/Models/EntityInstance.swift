import Foundation
import SwiftData

/// A concrete record created from an entity type, with actual values filled
/// into the properties defined by the type's trait groups and inline properties.
/// These are the characters, locations, factions, and objects that populate a campaign.
@Model
final class EntityInstance {
    var id: UUID = UUID()
    var name: String = ""
    var instanceDescription: String = ""
    var isRetired: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    // MARK: - Visibility Overrides

    /// Per-trait-group visibility overrides. Stored as encoded [UUID string : Visibility rawValue].
    /// When nil or missing for a given trait group, the trait group's default visibility applies.
    var visibilityOverridesData: Data?

    // MARK: - Relationships

    var campaign: Campaign?
    var entityType: EntityType?

    @Relationship(deleteRule: .cascade, inverse: \PropertyValue.entityInstance)
    var propertyValues: [PropertyValue]?

    // MARK: - Computed

    var allPropertyValues: [PropertyValue] { propertyValues ?? [] }

    var visibilityOverrides: [UUID: Visibility] {
        get {
            guard let data = visibilityOverridesData,
                  let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
                return [:]
            }
            var result: [UUID: Visibility] = [:]
            for (key, value) in dict {
                if let uuid = UUID(uuidString: key), let vis = Visibility(rawValue: value) {
                    result[uuid] = vis
                }
            }
            return result
        }
        set {
            let dict = Dictionary(uniqueKeysWithValues: newValue.map { ($0.key.uuidString, $0.value.rawValue) })
            visibilityOverridesData = try? JSONEncoder().encode(dict)
        }
    }

    // MARK: - Helpers

    /// Get the current value for a property definition, or nil if unset.
    func value(for definition: PropertyDefinition) -> PropertyValue? {
        allPropertyValues.first { $0.propertyDefinition?.id == definition.id }
    }

    /// Get or create a value for a property definition.
    func getOrCreateValue(for definition: PropertyDefinition) -> PropertyValue {
        if let existing = value(for: definition) {
            return existing
        }
        let newValue = PropertyValue(propertyDefinition: definition)
        newValue.entityInstance = self
        if propertyValues == nil { propertyValues = [] }
        propertyValues?.append(newValue)
        return newValue
    }

    /// Effective visibility for a given trait group on this instance.
    func effectiveVisibility(for traitGroup: TraitGroup) -> Visibility {
        visibilityOverrides[traitGroup.id] ?? traitGroup.defaultVisibility
    }

    /// Retire (mark as dead/destroyed/dissolved). Reversible.
    func retire() {
        isRetired = true
        modifiedAt = Date()
    }

    func unretire() {
        isRetired = false
        modifiedAt = Date()
    }

    // MARK: - Init

    init(name: String, entityType: EntityType? = nil, campaign: Campaign? = nil) {
        self.id = UUID()
        self.name = name
        self.entityType = entityType
        self.campaign = campaign
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}
