import Foundation
import SwiftData

// MARK: - Seeding

/// Creation-time seeding made collision-proof: every seeded record gets a
/// deterministic ID (hash of campaign ID + seed key) and a seedKey field.
/// If CloudKit ever merges two devices' copies anyway, the dedupe sweep on
/// campaign open resolves it silently by seedKey.
enum SeedService {

    struct EventTypeSeed {
        let key: String
        let name: String
        let iconName: String
        let colorHex: String
    }

    static let defaultEventTypes: [EventTypeSeed] = [
        EventTypeSeed(key: "narrative", name: "Narrative", iconName: "book.pages", colorHex: "#F59E0B"),
        EventTypeSeed(key: "session", name: "Session", iconName: "note.text", colorHex: "#3B82F6"),
        EventTypeSeed(key: "combat", name: "Combat", iconName: "burst.fill", colorHex: "#EF4444"),
        EventTypeSeed(key: "social", name: "Social", iconName: "person.2.fill", colorHex: "#8B5CF6"),
        EventTypeSeed(key: "discovery", name: "Discovery", iconName: "magnifyingglass", colorHex: "#10B981"),
        EventTypeSeed(key: "downtime", name: "Downtime", iconName: "moon.fill", colorHex: "#6B7280"),
        EventTypeSeed(key: "lore", name: "Lore", iconName: "globe.americas", colorHex: "#F97316"),
    ]

    /// Seed default event types into a campaign. Idempotent: safe to call
    /// on creation, on "restore defaults", or from a repair pass.
    static func seedDefaultEventTypes(into campaign: Campaign, context: ModelContext) {
        let existingKeys = Set(campaign.allEventTypes.compactMap(\.seedKey))
        for (index, seed) in defaultEventTypes.enumerated() where !existingKeys.contains(seed.key) {
            let eventType = EventType(
                name: seed.name,
                iconName: seed.iconName,
                colorHex: seed.colorHex,
                sortOrder: index
            )
            eventType.id = DeterministicID.uuid(campaignID: campaign.id, seedKey: "eventType.\(seed.key)")
            eventType.seedKey = seed.key
            eventType.campaign = campaign
            context.insert(eventType)
        }
    }

    /// Run on campaign open. If CloudKit merged duplicate seeds from two
    /// devices, keep the oldest per seedKey and repoint events off the rest.
    static func dedupeSeededRecords(in campaign: Campaign, context: ModelContext) {
        let seeded = campaign.allEventTypes.filter { $0.seedKey != nil }
        let grouped = Dictionary(grouping: seeded, by: { $0.seedKey! })
        for (_, duplicates) in grouped where duplicates.count > 1 {
            let sorted = duplicates.sorted { $0.id.uuidString < $1.id.uuidString }
            let keeper = sorted[0]
            for duplicate in sorted.dropFirst() {
                for event in (duplicate.events ?? []) {
                    event.eventType = keeper
                }
                context.delete(duplicate)
            }
        }
    }
}

// MARK: - Undo Support

extension ModelContext {
    /// Wrap a user-initiated mutation in a named undo group so ⌘Z and the
    /// Edit menu read correctly ("Undo Advance Date", "Undo Delete Event").
    func performUndoable<T>(_ actionName: String, _ body: () throws -> T) rethrows -> T {
        undoManager?.beginUndoGrouping()
        undoManager?.setActionName(actionName)
        defer {
            undoManager?.endUndoGrouping()
            // Persist each named action immediately. Autosave batches lazily,
            // and a CloudKit mirroring reset can refresh objects from disk in
            // between — an unsaved edit would silently vanish.
            if hasChanges { try? save() }
        }
        return try body()
    }

    /// Run a mutation with undo registration disabled. Required for P2P
    /// receive and any programmatic apply — ⌘Z must never "undo" data the
    /// user didn't author, which would corrupt received campaigns.
    func performWithoutUndo<T>(_ body: () throws -> T) rethrows -> T {
        let saved = undoManager
        undoManager = nil
        defer { undoManager = saved }
        return try body()
    }
}
