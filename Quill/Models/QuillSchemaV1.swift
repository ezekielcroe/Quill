import Foundation
import SwiftData

// MARK: - Schema V1

/// The first versioned schema. During development the store is reset
/// destructively on shape changes; the day a build leaves your machines,
/// every subsequent change becomes a new VersionedSchema plus a
/// MigrationStage below. Field discipline from that day: never reuse or
/// repurpose a field — only add.
enum QuillSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [
            Campaign.self,
            Player.self,
            CalendarSystem.self,
            EventType.self,
            ResolutionMechanic.self,
            TraitGroup.self,
            EntityTypeTraitLink.self,
            PropertyDefinition.self,
            PropertyValue.self,
            PropertyValueReference.self,
            EntityType.self,
            EntityInstance.self,
            ImageAsset.self,
            ImageAttachment.self,
            StoryThread.self,
            ProgressClock.self,
            ClockTick.self,
            CalendarEvent.self,
            EventEntityLink.self,
            ThreadEntityLink.self,
            EventThreadLink.self,
        ]
    }
}

// MARK: - Migration Plan

enum QuillMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [QuillSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []  // V1 → V2 stage lands here when V2 exists.
    }
}

// MARK: - Container Factory

enum QuillContainer {
    /// Production container: CloudKit-backed, undo-enabled.
    static func make() throws -> ModelContainer {
        let schema = Schema(versionedSchema: QuillSchemaV1.self)
        let configuration = ModelConfiguration(
            "Quill",
            schema: schema,
            cloudKitDatabase: .automatic
        )
        let container = try ModelContainer(
            for: schema,
            migrationPlan: QuillMigrationPlan.self,
            configurations: [configuration]
        )
        // Undo support for all user-initiated edits. P2P receive and
        // CloudKit remote changes must bypass this — see UndoSupport.
        container.mainContext.undoManager = UndoManager()
        container.mainContext.undoManager?.levelsOfUndo = 50
        return container
    }

    /// In-memory container for tests and previews.
    static func makeInMemory() throws -> ModelContainer {
        let schema = Schema(versionedSchema: QuillSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        container.mainContext.undoManager = UndoManager()
        return container
    }
}
