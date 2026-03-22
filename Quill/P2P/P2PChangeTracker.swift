//
//  P2PChangeTracker.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//

import SwiftUI
import Foundation
import SwiftData

// MARK: - P2P Change Tracker

/// Tracks entity modification timestamps between P2P snapshot receives.
/// Allows the player-side UI to show "what's new" after each GM push.
///
/// Storage: Uses UserDefaults keyed by campaign ID. Each entry is a dictionary
/// mapping entity UUID strings to their last-known modifiedAt timestamps.
///
/// Usage in P2PReceiverService (after applying a payload):
/// ```swift
/// let tracker = P2PChangeTracker()
/// let changes = tracker.detectChanges(in: campaign)
/// tracker.saveSnapshot(of: campaign)
/// // changes.newEntities, changes.updatedEntities are now available
/// ```

final class P2PChangeTracker {

    // MARK: - Change Detection Result

    struct ChangeReport {
        /// Entities that exist now but weren't in the previous snapshot.
        let newEntityIDs: Set<UUID>

        /// Entities whose modifiedAt changed since the previous snapshot.
        let updatedEntityIDs: Set<UUID>

        /// Events that are new since the previous snapshot.
        let newEventIDs: Set<UUID>

        /// The timestamp of the previous snapshot (nil if first receive).
        let previousSnapshotDate: Date?

        var hasChanges: Bool {
            !newEntityIDs.isEmpty || !updatedEntityIDs.isEmpty || !newEventIDs.isEmpty
        }

        var totalChanges: Int {
            newEntityIDs.count + updatedEntityIDs.count + newEventIDs.count
        }
    }

    // MARK: - Storage Keys

    private func entitySnapshotKey(for campaignID: UUID) -> String {
        "p2p_snapshot_entities_\(campaignID.uuidString)"
    }

    private func eventSnapshotKey(for campaignID: UUID) -> String {
        "p2p_snapshot_events_\(campaignID.uuidString)"
    }

    private func dateKey(for campaignID: UUID) -> String {
        "p2p_snapshot_date_\(campaignID.uuidString)"
    }

    // MARK: - Detect Changes

    /// Compare the current campaign state against the stored snapshot.
    /// Call this BEFORE saveSnapshot to get the diff.
    func detectChanges(in campaign: Campaign) -> ChangeReport {
        let campaignID = campaign.id

        // Load previous snapshot
        let previousEntities = loadEntitySnapshot(for: campaignID)
        let previousEvents = loadEventSnapshot(for: campaignID)
        let previousDate = loadSnapshotDate(for: campaignID)

        // Compare entities
        var newEntityIDs = Set<UUID>()
        var updatedEntityIDs = Set<UUID>()

        for entity in campaign.allEntityInstances {
            if let previousModified = previousEntities[entity.id] {
                // Entity existed before — check if modified
                if entity.modifiedAt > previousModified {
                    updatedEntityIDs.insert(entity.id)
                }
            } else {
                // New entity
                newEntityIDs.insert(entity.id)
            }
        }

        // Compare events
        let previousEventIDSet = Set(previousEvents.keys)
        let currentEventIDs = Set(campaign.allEvents.map(\.id))
        let newEventIDs = currentEventIDs.subtracting(previousEventIDSet)

        return ChangeReport(
            newEntityIDs: newEntityIDs,
            updatedEntityIDs: updatedEntityIDs,
            newEventIDs: newEventIDs,
            previousSnapshotDate: previousDate
        )
    }

    // MARK: - Save Snapshot

    /// Store the current campaign state as the baseline for future diffs.
    /// Call this AFTER detectChanges and after the UI has been updated.
    func saveSnapshot(of campaign: Campaign) {
        let campaignID = campaign.id

        // Entity snapshot: [UUID string : modifiedAt timestamp]
        var entityDict: [String: Double] = [:]
        for entity in campaign.allEntityInstances {
            entityDict[entity.id.uuidString] = entity.modifiedAt.timeIntervalSince1970
        }
        UserDefaults.standard.set(entityDict, forKey: entitySnapshotKey(for: campaignID))

        // Event snapshot: [UUID string : 1] (just tracking existence)
        var eventDict: [String: Double] = [:]
        for event in campaign.allEvents {
            eventDict[event.id.uuidString] = 1.0
        }
        UserDefaults.standard.set(eventDict, forKey: eventSnapshotKey(for: campaignID))

        // Snapshot date
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: dateKey(for: campaignID))
    }

    // MARK: - Clear

    /// Remove stored snapshot for a campaign (e.g., when deleting a received campaign).
    func clearSnapshot(for campaignID: UUID) {
        UserDefaults.standard.removeObject(forKey: entitySnapshotKey(for: campaignID))
        UserDefaults.standard.removeObject(forKey: eventSnapshotKey(for: campaignID))
        UserDefaults.standard.removeObject(forKey: dateKey(for: campaignID))
    }

    // MARK: - Internal

    private func loadEntitySnapshot(for campaignID: UUID) -> [UUID: Date] {
        guard let dict = UserDefaults.standard.dictionary(forKey: entitySnapshotKey(for: campaignID)) as? [String: Double] else {
            return [:]
        }
        var result: [UUID: Date] = [:]
        for (key, timestamp) in dict {
            if let uuid = UUID(uuidString: key) {
                result[uuid] = Date(timeIntervalSince1970: timestamp)
            }
        }
        return result
    }

    private func loadEventSnapshot(for campaignID: UUID) -> [UUID: Double] {
        guard let dict = UserDefaults.standard.dictionary(forKey: eventSnapshotKey(for: campaignID)) as? [String: Double] else {
            return [:]
        }
        var result: [UUID: Double] = [:]
        for (key, val) in dict {
            if let uuid = UUID(uuidString: key) {
                result[uuid] = val
            }
        }
        return result
    }

    private func loadSnapshotDate(for campaignID: UUID) -> Date? {
        let timestamp = UserDefaults.standard.double(forKey: dateKey(for: campaignID))
        return timestamp > 0 ? Date(timeIntervalSince1970: timestamp) : nil
    }
}

// MARK: - "Updated" Badge

/// A small badge shown on entity rows in the player view
/// when the entity has been modified since the last snapshot.
struct UpdatedBadge: View {
    var body: some View {
        Text("Updated")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.blue)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.blue.opacity(0.1))
            .clipShape(Capsule())
    }
}

/// A small badge for newly added entities.
struct NewBadge: View {
    var body: some View {
        Text("New")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.green)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.green.opacity(0.1))
            .clipShape(Capsule())
    }
}
