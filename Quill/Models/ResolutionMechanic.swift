import Foundation
import SwiftData

/// A structured reference card describing a resolution procedure.
/// Not executable — stores prose descriptions and tagged property references
/// so the GM sees a live reference card with current values during play.
@Model
final class ResolutionMechanic {
    var id: UUID = UUID()
    var name: String = ""
    var procedureDescription: String = ""
    var notes: String = ""
    var sortOrder: Int = 0

    /// UUIDs of PropertyDefinitions this mechanic draws from.
    /// Used to display live values on the reference card.
    var taggedPropertyIDs: [UUID] = []

    // MARK: - Relationships

    var campaign: Campaign?

    /// Resolve tagged property definitions from the campaign.
    func taggedProperties(in campaign: Campaign?) -> [PropertyDefinition] {
        guard let campaign else { return [] }
        let allDefs = campaign.allTraitGroups.flatMap { $0.allProperties }
            + campaign.allEntityTypes.flatMap { $0.allInlineProperties }
        return taggedPropertyIDs.compactMap { id in
            allDefs.first { $0.id == id }
        }
    }

    // MARK: - Init

    init(name: String, description: String = "", notes: String = "") {
        self.id = UUID()
        self.name = name
        self.procedureDescription = description
        self.notes = notes
    }
}
