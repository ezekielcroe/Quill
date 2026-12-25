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
    @ScaledMetric private var narrowestCard: CGFloat = 296

    var body: some View {
        let threads = campaign.allThreads.filter { isShowingArchived || !$0.isArchived }.inOrder
        let looseTracks = campaign.looseTracks
        let archivedTracks = isShowingArchived ? campaign.allTracks.filter(\.isArchived).inOrder : []
        CardPage { fold in
            let open = threads.filter { !$0.isResolved }
            if !open.isEmpty {
                CardGroup(title: "Open", narrowest: narrowestCard, fold: fold) {
                    ForEach(open) { ThreadCard(thread: $0, campaign: campaign, showsStory: true).card() }
                }
            }
            ThreadPanel(title: "Resolved", threads: threads.filter(\.isResolved), campaign: campaign)
            TrackPanel(title: "Tracks without a thread", tracks: looseTracks, campaign: campaign)
            TrackPanel(title: "Archived tracks", tracks: archivedTracks, campaign: campaign)
        }
        .navigationTitle("Threads")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("New Thread") { isNamingThread = true }
                    Button("New Track") { isAddingTrack = true }
                }
            }
            ShowArchivedItem(isOn: $isShowingArchived)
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
                    Button("Add Thread") { isNamingThread = true }.filledButton()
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

private struct ThreadPanel: View {
    let title: String
    let threads: [StoryThread]
    let campaign: Campaign

    var body: some View {
        if !threads.isEmpty {
            Panel(title) {
                ForEach(threads) { LinkedRecordRow(item: $0, campaign: campaign).recordMenu(for: $0) }
            }
        }
    }
}

private struct TrackPanel: View {
    let title: String
    let tracks: [Track]
    let campaign: Campaign

    var body: some View {
        if !tracks.isEmpty {
            Panel(title) {
                ForEach(tracks) { TrackRow(track: $0, campaign: campaign, showsThread: true) }
            }
        }
    }
}

// MARK: - Card

/// A thread with its tracks strung along it, on the Table and on its own
/// screen.
struct ThreadCard: View {
    let thread: StoryThread
    let campaign: Campaign
    /// What it is about and the events that move it, where there is room.
    var showsStory = false

    var body: some View {
        let tracks = thread.activeTracks
        let tint = thread.tint(in: campaign)
        VStack(alignment: .leading, spacing: Strand.reach) {
            HStack(spacing: 12) {
                RowLink(to: .thread(thread.id)) {
                    Text(thread.name).font(.story(.headline, weight: .semibold))
                    if thread.isArchived { ArchivedLabel() }
                }
                ShareMenu(item: thread, campaign: campaign, namesAudience: showsStory)
            }
            .recordMenu(for: thread)
            if showsStory { story(tint: tint) }
            ForEach(tracks) { track in
                TrackRow(track: track, campaign: campaign,
                         strand: Strand(color: tint, continues: track.id != tracks.last?.id))
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func story(tint: Color) -> some View {
        if !thread.text.isEmpty {
            Text(thread.text).font(.story(.subheadline)).foregroundStyle(.secondary).lineLimit(3)
        }
        TagNames(tags: thread.tags)
        if let today = campaign.calendarSystem?.currentEpochDay {
            EventLine(events: (thread.events ?? []).filter(\.isOnCalendar).inOrder, today: today, tint: tint)
        }
    }
}

/// A thread's events in order: a full mark for each one that has begun, and an
/// empty one for each still to come.
private struct EventLine: View {
    /// Those with a date, earliest first.
    let events: [CalendarEvent]
    let today: Int
    let tint: Color

    private static let most = 9

    var body: some View {
        if !events.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    ForEach(shown) { event in
                        if event.id != shown.first?.id { Rectangle().fill(tint.opacity(0.4)).frame(width: 20, height: 2) }
                        DieShape(die: .d8)
                            .inset(by: 0.75)
                            .stroke(tint, lineWidth: 1.5)
                            .background { DieShape(die: .d8).fill(days(until: event) <= 0 ? tint : .clear) }
                            .frame(width: 12, height: 12)
                    }
                }
                caption.font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    /// Around today, when there are too many for one line.
    private var shown: ArraySlice<CalendarEvent> {
        let past = events.count { days(until: $0) < 0 }
        let start = max(min(past - Self.most / 2, events.count - Self.most), 0)
        return events[start...].prefix(Self.most)
    }

    private var caption: Text? {
        if let next = events.first(where: { days(until: $0) >= 0 }) { return next.name(after: daysAway(days(until: next))) }
        return events.last?.name(after: "Last")
    }

    private func days(until event: CalendarEvent) -> Int { (event.startEpochDay ?? today) - today }
}

// MARK: - Detail

struct ThreadDetailView: View {
    let thread: StoryThread
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        RecordPage {
            Section {
                RecordHeader(record: thread, campaign: campaign)
                Toggle("Resolved", isOn: Binding(get: { thread.isResolved }, set: setResolved))
            }
            RecordTextSection(record: thread)
            Section("Tracks") {
                ForEach(thread.activeTracks) { TrackRow(track: $0, campaign: campaign) }
                NewTrackButton(campaign: campaign, thread: thread)
            }
        } links: {
            LinkedRecordsSection(linked: (thread.events ?? []).inOrder,
                                 candidates: campaign.allEvents.inOrder,
                                 campaign: campaign, toggle: toggle)
            HandoutsSection(handouts: thread.handouts, owner: .thread(thread), campaign: campaign)
            NotesSection(item: thread, campaign: campaign)
        }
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
