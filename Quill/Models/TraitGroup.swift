import Foundation
import SwiftData

/// A named collection of typed properties, defined once in the campaign's
/// system setup and attachable to any number of entity types.
///
/// Examples: "Physical Attributes", "Social Skills", "Ship Systems"
@Model
final class TraitGroup {
    var id: UUID = UUID()
    var name: String = ""
    var groupDescription: String = ""
    var sortOrder: Int = 0
    var visibilityRaw: String = Visibility.partyVisible.rawValue

    // MARK: - Relationships

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \PropertyDefinition.traitGroup)
    var propertyDefinitions: [PropertyDefinition]?

    // MARK: - Computed

    var defaultVisibility: Visibility {
        get { Visibility(rawValue: visibilityRaw) ?? .partyVisible }
        set { visibilityRaw = newValue.rawValue }
    }

    var allProperties: [PropertyDefinition] { propertyDefinitions ?? [] }

    var sortedProperties: [PropertyDefinition] {
        allProperties.sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: - Init

    init(name: String, description: String = "", visibility: Visibility = .partyVisible, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.groupDescription = description
        self.visibilityRaw = visibility.rawValue
        self.sortOrder = sortOrder
    }
}
