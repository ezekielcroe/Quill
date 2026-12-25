import SwiftUI
import SwiftData

// MARK: - App Entry

/// Owns what lives as long as the app: the model container and the table
/// host. Views receive them through the environment, so moving between
/// screens never ends a session.
@main
struct QuillApp: App {
    private let container: ModelContainer
    @State private var sessionCoordinator = SessionCoordinator()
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
            RootView()
                .environment(sessionCoordinator)
                .environment(tableHost)
        }
        .modelContainer(container)
        #if os(iOS)
        .onChange(of: scenePhase) { _, phase in tableHost.appChanged(to: phase) }
        #endif
        #if os(macOS)
        .commands {
            CommandGroup(replacing: .undoRedo) {
                UndoRedoCommands()
            }
        }
        #endif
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

/// Branches on campaign selection and source. Local campaigns open the GM
/// workspace; received campaigns open the player view — the branch the old
/// RootView never took.
struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SessionCoordinator.self) private var session

    @Query(sort: \Campaign.modifiedAt, order: .reverse)
    private var campaigns: [Campaign]

    @State private var selectedCampaignID: UUID?
    @State private var showJoinSession = false

    private var selectedCampaign: Campaign? {
        campaigns.first { $0.id == selectedCampaignID }
    }

    var body: some View {
        Group {
            if let campaign = selectedCampaign {
                if campaign.isReadOnly {
                    PlayerCampaignView(campaign: campaign) {
                        selectedCampaignID = nil
                    }
                } else {
                    GMCampaignView(campaign: campaign) {
                        selectedCampaignID = nil
                    }
                }
            } else {
                campaignPicker
            }
        }
    }

    private var campaignPicker: some View {
        CampaignListView(campaigns: campaigns) { campaign in
            open(campaign)
        }
        .toolbar {
            ToolbarItem {
                Button("Join Session", systemImage: "dot.radiowaves.left.and.right") {
                    showJoinSession = true
                }
            }
        }
        .sheet(isPresented: $showJoinSession) {
            NavigationStack {
                BrowseSessionsView { received in
                    showJoinSession = false
                    open(received)
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        // Closing the sheet does NOT stop the session; the
                        // coordinator is app-scoped and pushes keep landing.
                        Button("Done") { showJoinSession = false }
                    }
                }
            }
        }
    }

    private func open(_ campaign: Campaign) {
        // Repair pass on every open: dedupe any CloudKit-merged seeds.
        if !campaign.isReadOnly {
            modelContext.performWithoutUndo {
                SeedService.dedupeSeededRecords(in: campaign, context: modelContext)
            }
        }
        selectedCampaignID = campaign.id
    }
}
