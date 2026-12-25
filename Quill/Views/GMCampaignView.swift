import SwiftData
import SwiftUI

/// A campaign: the sidebar, and whichever screen is open beside it.
struct GMCampaignView: View {
    let campaign: Campaign
    @Bindable var router: Router
    let onClose: () -> Void

    var body: some View {
        NavigationSplitView(columnVisibility: $router.columns) {
            List(Destination.sidebar, selection: $router.root) { destination in
                Label(destination.label, systemImage: destination.systemImage)
                    .listItemTint(Color.accent)
            }
            // Fills the selected row, which has white text.
            .tint(Color.accentFill)
            #if os(iOS)
            .scrollContentBackground(.hidden)
            .background(.page)
            #endif
            .navigationTitle(campaign.name)
            #if os(macOS)
            // Any narrower and the Mac moves these buttons into a menu.
            .navigationSplitViewColumnWidth(min: 240, ideal: 260)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Campaigns", systemImage: "chevron.backward", action: onClose)
                        .help("Go back to your campaigns")
                }
                ToolbarItem {
                    Button("Find", systemImage: "magnifyingglass") { router.isFinding = true }
                        .help("Find anything in this campaign (⌘K)")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { router.isWritingNote = true } label: {
                    Label("New Note", systemImage: "square.and.pencil").frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .buttonStyle(.bordered)
                .padding(16)
                .help("Write down an idea (⇧⌘N)")
            }
        } detail: {
            NavigationStack(path: $router.path) {
                CampaignScreen(destination: router.root ?? .table, campaign: campaign, onClose: onClose)
                    .navigationDestination(for: Destination.self) {
                        CampaignScreen(destination: $0, campaign: campaign, onClose: onClose)
                    }
                    .onAppear { router.sectionAppeared(router.root ?? .table) }
            }
            // A stack of its own for each section, so that every change of
            // section makes the first screen appear.
            .id(router.root)
        }
        .sheet(isPresented: $router.isFinding) {
            FindView(campaign: campaign) { router.jump(to: $0) }
        }
        .sheet(isPresented: $router.isWritingNote) { NewNoteSheet(campaign: campaign) }
        .focusedSceneValue(router)
    }
}

/// Reaches the open campaign from the menu bar and the keyboard, whichever
/// screen it is on.
struct CampaignCommands: Commands {
    @FocusedValue(Router.self) private var router

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Note") { router?.isWritingNote = true }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(router == nil)
            Button("Find in Campaign…") { router?.isFinding = true }
                .keyboardShortcut("k")
                .disabled(router == nil)
        }
    }
}

/// The screen for a destination.
private struct CampaignScreen: View {
    let destination: Destination
    let campaign: Campaign
    let onClose: () -> Void

    var body: some View {
        #if os(macOS)
        // A Mac sidebar has no title of its own.
        screen.navigationSubtitle(campaign.name)
        #else
        screen.undoButton()
        #endif
    }

    @ViewBuilder private var screen: some View {
        switch destination {
        case .table: TableScreen(campaign: campaign)
        case .bank: BankView(campaign: campaign)
        case .calendar: CalendarView(campaign: campaign)
        case .threads: ThreadListView(campaign: campaign)
        case .handouts: HandoutListView(campaign: campaign)
        case .players: PlayersView(campaign: campaign)
        case .settings: SettingsView(campaign: campaign, onClose: onClose)
        case .shareHistory: ShareHistoryView(campaign: campaign)
        case .note(let id):
            RecordScreen(record: campaign.notes?.first { $0.id == id }) { NoteDetailView(note: $0, campaign: campaign) }
        case .event(let id):
            RecordScreen(record: campaign.allEvents.first { $0.id == id }) { EventDetailView(event: $0, campaign: campaign) }
        case .thread(let id):
            RecordScreen(record: campaign.allThreads.first { $0.id == id }) { ThreadDetailView(thread: $0, campaign: campaign) }
        case .track(let id):
            RecordScreen(record: campaign.allTracks.first { $0.id == id }) { TrackDetailView(track: $0, campaign: campaign) }
        case .handout(let id):
            RecordScreen(record: campaign.allHandouts.first { $0.id == id }) { HandoutDetailView(handout: $0, campaign: campaign) }
        }
    }
}

/// Shows a record, or says so if it was deleted, here or on another device.
struct RecordScreen<Record: KeptRecord, Content: View>: View {
    let record: Record?
    @ViewBuilder let content: (Record) -> Content

    var body: some View {
        if let record {
            content(record)
                .recordActions(for: record)
                // The first field already shows the name in large type.
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        } else {
            EmptyHint(icon: "questionmark.circle", title: "\(Record.kind) not found",
                      message: "It has been deleted, here or on another device.")
        }
    }
}
