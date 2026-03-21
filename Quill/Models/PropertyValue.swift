import Foundation
import SwiftData
import SwiftUI

/// Stores the actual value for a specific property definition on a specific
/// entity instance. Uses optional typed fields to handle the polymorphic
/// nature of property values across the eight property types.
@Model
final class PropertyValue {
    var id: UUID = UUID()

    // MARK: - Value Storage (one populated per property type)

    /// For .number type
    var numberValue: Double?

    /// For .text type
    var textValue: String?

    /// For .boolean type
    var boolValue: Bool?

    /// For .dieValue type — the die type (d4, d6, etc.)
    var dieTypeRaw: String?

    /// For .dieValue type — the quantity of dice
    var dieQuantity: Int?

    /// For .enumeration type — the selected option
    var enumValue: String?

    /// For .track type — how many segments are filled
    var trackFilledSegments: Int?

    /// For .reference type — the UUID of the referenced entity instance
    var referenceEntityID: UUID?

    /// For .multiReference type — ordered list of referenced entity instance UUIDs.
    /// Stored as JSON-encoded [String] for SwiftData compatibility.
    var multiReferenceData: Data?

    // MARK: - Relationships

    var propertyDefinition: PropertyDefinition?
    var entityInstance: EntityInstance?

    // MARK: - Computed

    var dieType: DieType? {
        get { dieTypeRaw.flatMap { DieType(rawValue: $0) } }
        set { dieTypeRaw = newValue?.rawValue }
    }

    /// Ordered list of referenced entity IDs for multiReference properties.
    var multiReferenceIDs: [UUID] {
        get {
            guard let data = multiReferenceData,
                  let strings = try? JSONDecoder().decode([String].self, from: data) else {
                return []
            }
            return strings.compactMap { UUID(uuidString: $0) }
        }
        set {
            let strings = newValue.map(\.uuidString)
            multiReferenceData = try? JSONEncoder().encode(strings)
        }
    }

    /// Whether this value has been explicitly set (not just defaults).
    var hasValue: Bool {
        guard let def = propertyDefinition else { return false }
        switch def.propertyType {
        case .number: return numberValue != nil
        case .text: return textValue != nil && !textValue!.isEmpty
        case .boolean: return boolValue != nil
        case .dieValue: return dieTypeRaw != nil
        case .enumeration: return enumValue != nil
        case .track: return trackFilledSegments != nil
        case .reference: return referenceEntityID != nil
        case .multiReference: return !multiReferenceIDs.isEmpty
        case .computed: return false
        }
    }

    /// A short display string for the value.
    var displayString: String {
        guard let def = propertyDefinition else { return "—" }
        switch def.propertyType {
        case .number:
            guard let n = numberValue else { return "—" }
            return def.isDecimal ? String(format: "%.1f", n) : String(Int(n))
        case .text:
            return textValue ?? "—"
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
            return referenceEntityID != nil ? "(linked)" : "—"
        case .multiReference:
            let count = multiReferenceIDs.count
            if count == 0 { return "—" }
            return "\(count) linked"
        case .computed: return "—"
        }
    }

    // MARK: - Multi-Reference Helpers

    /// Add an entity reference to the list. No-op if already present.
    func addReference(_ entityID: UUID) {
        var ids = multiReferenceIDs
        guard !ids.contains(entityID) else { return }
        ids.append(entityID)
        multiReferenceIDs = ids
    }

    /// Remove an entity reference from the list.
    func removeReference(_ entityID: UUID) {
        var ids = multiReferenceIDs
        ids.removeAll { $0 == entityID }
        multiReferenceIDs = ids
    }

    /// Move a reference within the list (for reordering).
    func moveReference(from source: IndexSet, to destination: Int) {
        var ids = multiReferenceIDs
        ids.move(fromOffsets: source, toOffset: destination)
        multiReferenceIDs = ids
    }

    /// Resolve multi-reference IDs to actual entity instances from the campaign.
    func resolvedReferences(in campaign: Campaign?) -> [EntityInstance] {
        guard let campaign else { return [] }
        return multiReferenceIDs.compactMap { id in
            campaign.allEntityInstances.first { $0.id == id }
        }
    }

    // MARK: - Init

    init(propertyDefinition: PropertyDefinition? = nil) {
        self.id = UUID()
        self.propertyDefinition = propertyDefinition
    }
}
