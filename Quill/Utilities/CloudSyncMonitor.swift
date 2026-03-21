import Foundation
import CoreData
import Combine

/// Monitors CloudKit sync status via Core Data notifications.
/// SwiftData uses NSPersistentCloudKitContainer under the hood,
/// so these notifications fire automatically when cloudKitDatabase
/// is enabled on the ModelConfiguration.
@Observable
final class CloudSyncMonitor {

    // MARK: - State

    enum SyncState: Equatable {
        case idle
        case syncing
        case succeeded
        case failed(String)

        static func == (lhs: SyncState, rhs: SyncState) -> Bool {
            switch (lhs, rhs) {
            case (.idle, .idle), (.syncing, .syncing), (.succeeded, .succeeded):
                return true
            case (.failed(let a), .failed(let b)):
                return a == b
            default:
                return false
            }
        }
    }

    private(set) var state: SyncState = .idle
    private(set) var lastSyncDate: Date?
    private(set) var lastError: String?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init() {
        NotificationCenter.default.publisher(
            for: NSPersistentCloudKitContainer.eventChangedNotification
        )
        .compactMap { notification in
            notification.userInfo?[
                NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            ] as? NSPersistentCloudKitContainer.Event
        }
        .receive(on: DispatchQueue.main)
        .sink { [weak self] event in
            self?.handleEvent(event)
        }
        .store(in: &cancellables)
    }

    // MARK: - Event Handling

    private func handleEvent(_ event: NSPersistentCloudKitContainer.Event) {
        if event.endDate == nil {
            // Event is in progress
            state = .syncing
            lastError = nil
        } else if let error = event.error {
            state = .failed(error.localizedDescription)
            lastError = error.localizedDescription
        } else {
            state = .succeeded
            lastSyncDate = event.endDate
            lastError = nil
        }
    }

    // MARK: - Display Helpers

    /// A short human-readable description of the current sync state.
    var statusText: String {
        switch state {
        case .idle:
            return "iCloud"
        case .syncing:
            return "Syncing..."
        case .succeeded:
            if let date = lastSyncDate {
                let formatter = RelativeDateTimeFormatter()
                formatter.unitsStyle = .abbreviated
                return "Synced \(formatter.localizedString(for: date, relativeTo: Date()))"
            }
            return "Synced"
        case .failed(let error):
            return "Sync error: \(error)"
        }
    }

    /// SF Symbol name for the current sync state.
    var iconName: String {
        switch state {
        case .idle: return "icloud"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .succeeded: return "checkmark.icloud.fill"
        case .failed: return "exclamationmark.icloud"
        }
    }

    /// Whether the current state represents an error.
    var hasError: Bool {
        if case .failed = state { return true }
        return false
    }
}
