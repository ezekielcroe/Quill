import SwiftData
import SwiftUI

/// Owns what lives as long as the app: the stored campaigns, the undo
/// history and the table host. Views receive them through the environment,
/// so moving between screens never ends a session.
@main
struct QuillApp: App {
    private let container: ModelContainer
    /// Why the stored campaigns couldn't be opened, if they couldn't.
    private let openingError: (any Error)?
    @State private var tableHost = TableHost()
    @State private var undoHistory: UndoHistory
    #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    #endif

    init() {
        let container: ModelContainer
        do {
            container = try QuillContainer.make()
            openingError = nil
        } catch {
            // Empty and never shown. It lets the app start and say so.
            container = try! QuillContainer.makeInMemory()
            openingError = error
        }
        self.container = container
        _undoHistory = State(initialValue: UndoHistory(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let openingError {
                    CannotOpenView(error: openingError)
                } else {
                    RootView()
                }
            }
            .environment(tableHost)
            .environment(undoHistory)
        }
        .modelContainer(container)
        #if os(iOS)
        .onChange(of: scenePhase) { _, phase in tableHost.appChanged(to: phase) }
        #endif
        .commands {
            CampaignCommands()
            UndoCommands(history: undoHistory)
        }
    }
}
