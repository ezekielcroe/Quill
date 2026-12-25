import SwiftUI
import SwiftData

// MARK: - App Entry

/// Owns what lives as long as the app: the model container and the table
/// host. Views receive them through the environment, so moving between
/// screens never ends a session.
@main
struct QuillApp: App {
    private let container: ModelContainer
    @State private var tableHost = TableHost()
    #if os(iOS)
    @Environment(\.scenePhase) private var scenePhase
    #endif

    init() {
        do {
            container = try QuillContainer.make()
        } catch {
            fatalError("Failed to create model container: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView().environment(tableHost)
        }
        .modelContainer(container)
        #if os(iOS)
        .onChange(of: scenePhase) { _, phase in tableHost.appChanged(to: phase) }
        #endif
        .commands {
            CampaignCommands()
            #if os(macOS)
            CommandGroup(replacing: .undoRedo) {
                UndoRedoCommands()
            }
            #endif
        }
    }
}

#if os(macOS)
/// Edit-menu undo/redo wired to the main context's undo manager so action
/// names ("Undo Advance Date") surface in the menu.
struct UndoRedoCommands: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Button("Undo") { modelContext.undoManager?.undo() }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(modelContext.undoManager?.canUndo != true)
        Button("Redo") { modelContext.undoManager?.redo() }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(modelContext.undoManager?.canRedo != true)
    }
}
#endif

// MARK: - Root View

/// The list of campaigns, or the one that is open. An iPhone goes straight
/// to a campaign's bank.
struct RootView: View {
    @Query(sort: \Campaign.openedAt, order: .reverse) private var campaigns: [Campaign]
    @Environment(\.modelContext) private var modelContext
    @State private var openCampaignID: UUID?

    var body: some View {
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            PhoneView(campaigns: campaigns, openCampaignID: openCampaignID, onOpen: open)
        } else {
            library
        }
        #else
        library
        #endif
    }

    @ViewBuilder private var library: some View {
        if let campaign = campaigns.first(where: { $0.id == openCampaignID }) {
            GMCampaignView(campaign: campaign) { openCampaignID = nil }
        } else {
            CampaignListView(campaigns: campaigns, onOpen: open)
        }
    }

    private func open(_ campaign: Campaign) {
        modelContext.performWithoutUndo { campaign.openedAt = Date() }
        openCampaignID = campaign.id
    }
}
