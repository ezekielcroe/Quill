import SwiftData
import SwiftUI

// MARK: - List

struct ThreadListView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router
    @State private var isShowingArchived = false
    @State private var isNamingThread = false
    @State private var isAddingTrack = false

    var body: some View {
        let threads = campaign.allThreads.filter { isShowingArchived || !$0.isArchived }.inOrder
        let looseTracks = campaign.looseTracks
        let archivedTracks = isShowingArchived ? campaign.allTracks.filter(\.isArchived).inOrder : []
        Form {
            ThreadSection(title: "Open", threads: threads.filter { !$0.isResolved }, campaign: campaign)
            ThreadSection(title: "Resolved", threads: threads.filter(\.isResolved), campaign: campaign)
            TrackListSection(title: "Tracks without a thread", tracks: looseTracks, campaign: campaign)
            TrackListSection(title: "Archived tracks", tracks: archivedTracks, campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle("Threads")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("New Thread") { isNamingThread = true }
                    Button("New Track") { isAddingTrack = true }
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Toggle("Show Archived", systemImage: "archivebox", isOn: $isShowingArchived)
            }
        }
        .sheet(isPresented: $isNamingThread) { NameSheet(title: "New Thread", onCreate: create) }
        .sheet(isPresented: $isAddingTrack) { NewTrackSheet(campaign: campaign) }
        .overlay {
            let isEmpty = threads.isEmpty && looseTracks.isEmpty && archivedTracks.isEmpty
            if isEmpty, !campaign.allThreads.isEmpty || !campaign.allTracks.isEmpty {
                AllArchivedHint { isShowingArchived = true }
            } else if isEmpty {
                EmptyHint(icon: Destination.threads.systemImage, title: "No threads yet",
                          message: "A thread is a storyline your table is following, with the tracks and events that move it.") {
                    Button("New Thread") { isNamingThread = true }
                }
            }
        }
    }

    private func create(named name: String) {
        let thread = StoryThread(name: name)
        modelContext.performUndoable("Add Thread") {
            modelContext.insert(thread)
            thread.campaign = campaign
        }
        router.open(.thread(thread.id))
    }
}

private struct ThreadSection: View {
    let title: String
    let threads: [StoryThread]
    let campaign: Campaign

    var body: some View {
        if !threads.isEmpty {
            Section(title) {
                ForEach(threads) { ThreadRow(thread: $0, campaign: campaign) }
            }
        }
    }
}

private struct TrackListSection: View {
    let title: String
    let tracks: [Track]
    let campaign: Campaign

    var body: some View {
        if !tracks.isEmpty {
            Section(title) {
                ForEach(tracks) { TrackRow(track: $0, campaign: campaign, showsThread: true) }
            }
        }
    }
}

struct ThreadRow: View {
    let thread: StoryThread
    let campaign: Campaign

    var body: some View {
        let tracks = thread.activeTracks
        NavigationLink(value: Destination.thread(thread.id)) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(thread.name)
                    if !tracks.isEmpty {
                        Text(tracks.map { "\($0.name) \($0.summary)" }.joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if thread.tags?.isEmpty == false { TagNames(tags: thread.tags ?? []) }
                }
                Spacer()
                if thread.isArchived { ArchivedLabel() }
                AudienceLabel(audience: thread.audience, campaign: campaign)
            }
        }
        .recordMenu(for: thread)
    }
}

// MARK: - Detail

struct ThreadDetailView: View {
    let thread: StoryThread
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Form {
            Section {
                RecordHeader(record: thread, campaign: campaign)
                Toggle("Resolved", isOn: Binding(get: { thread.isResolved }, set: setResolved))
            }
            RecordTextSection(record: thread)
            Section("Tracks") {
                ForEach(thread.activeTracks) { TrackRow(track: $0, campaign: campaign) }
                NewTrackButton(campaign: campaign, thread: thread)
            }
            LinkedRecordsSection(linked: (thread.events ?? []).inOrder,
                                 candidates: campaign.allEvents.inOrder,
                                 campaign: campaign, toggle: toggle)
            HandoutsSection(handouts: thread.handouts, owner: .thread(thread), campaign: campaign)
            NotesSection(item: thread, campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle(thread.name)
    }

    private func setResolved(_ isResolved: Bool) {
        modelContext.performUndoable(isResolved ? "Resolve Thread" : "Reopen Thread") {
            thread.isResolved = isResolved
            thread.touch()
        }
    }

    private func toggle(_ event: CalendarEvent) {
        modelContext.performUndoable("Change Events") { event.toggleLink(to: thread) }
    }
}

extension CalendarEvent {
    func toggleLink(to thread: StoryThread) {
        var linked = threads ?? []
        if linked.contains(thread) { linked.removeAll { $0 == thread } } else { linked.append(thread) }
        threads = linked
        touch()
    }
}
