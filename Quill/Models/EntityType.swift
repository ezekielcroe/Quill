import Foundation
import SwiftData

/// A named template that composes one or more trait groups, optionally adding
/// type-specific inline properties. The GM creates entity types for Characters,
/// NPCs, Factions, Ships, Locations, etc.
@Model
final class EntityType {
    var id: UUID = UUID()
    var name: String = ""
    var typeDescription: String = ""
    var iconName: String = "folder"
    var colorHex: String = "#6B7280"
    var sortOrder: Int = 0
    var defaultVisibilityRaw: String = Visibility.partyVisible.rawValue

    // MARK: - Relationships

    var campaign: Campaign?

    /// Trait groups attached to this entity type.
    /// Stored as an ordered array of trait group IDs for the many-to-many relationship.
    var traitGroupIDs: [UUID] = []

    /// Additional inline properties specific to this entity type.
    @Relationship(deleteRule: .cascade, inverse: \PropertyDefinition.entityType)
    var inlineProperties: [PropertyDefinition]?

    @Relationship(deleteRule: .cascade, inverse: \EntityInstance.entityType)
    var instances: [EntityInstance]?

    // MARK: - Computed

    var defaultVisibility: Visibility {
        get { Visibility(rawValue: defaultVisibilityRaw) ?? .partyVisible }
        set { defaultVisibilityRaw = newValue.rawValue }
    }

    var allInlineProperties: [PropertyDefinition] { inlineProperties ?? [] }
    var allInstances: [EntityInstance] { instances ?? [] }

    var sortedInlineProperties: [PropertyDefinition] {
        allInlineProperties.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Resolves trait groups from the campaign's trait group library using stored IDs.
    func resolvedTraitGroups(from campaign: Campaign?) -> [TraitGroup] {
        guard let campaign else { return [] }
        return traitGroupIDs.compactMap { id in
            campaign.allTraitGroups.first { $0.id == id }
        }
    }

    /// All property definitions: from attached trait groups + inline properties.
    func allPropertyDefinitions(from campaign: Campaign?) -> [PropertyDefinition] {
        let fromGroups = resolvedTraitGroups(from: campaign)
            .flatMap { $0.sortedProperties }
        let inline = sortedInlineProperties
        return fromGroups + inline
    }

    // MARK: - Init

    init(name: String, description: String = "", iconName: String = "folder", colorHex: String = "#6B7280") {
        self.id = UUID()
        self.name = name
        self.typeDescription = description
        self.iconName = iconName
        self.colorHex = colorHex
    }
}
