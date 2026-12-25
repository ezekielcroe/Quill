import Foundation
import SwiftData

/// Opens the store. There is no migration plan because the app has no users
/// yet. Add one before the first release that has to keep people's data.
enum QuillContainer {
    static let schema = Schema([
        Campaign.self,
        Note.self,
        Tag.self,
        CalendarSystem.self,
        CalendarEvent.self,
        StoryThread.self,
        Track.self,
        TrackStep.self,
        Handout.self,
        Player.self,
        Stat.self,
        StatValue.self,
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
