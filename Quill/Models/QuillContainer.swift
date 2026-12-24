import Foundation
import SwiftData

/// Opens the store. There is no migration plan because the app has no users
/// yet. Add one before the first release that has to keep people's data.
enum QuillContainer {
    static let schema = Schema([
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
        Handout.self,
        ShareRecord.self,
    ])

    /// The app's own store, synced through iCloud.
    static func make() throws -> ModelContainer {
        try open(ModelConfiguration("Quill", schema: schema, cloudKitDatabase: .automatic))
    }

    /// For tests and previews.
    static func makeInMemory() throws -> ModelContainer {
        try open(ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private static func open(_ configuration: ModelConfiguration) throws -> ModelContainer {
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let undoManager = UndoManager()
        undoManager.levelsOfUndo = 50
        container.mainContext.undoManager = undoManager
        return container
    }
}
