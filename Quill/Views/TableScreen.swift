import SwiftData
import SwiftUI

/// Where the GM runs the session from. Everything a session needs is here,
/// in as many columns as the window has room for.
struct TableScreen: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @State private var notice: Notice?
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    /// Grows with the text size, so large text gets fewer columns.
    #if os(iOS)
    @ScaledMetric private var narrowestColumn: CGFloat = 340
    #else
    @ScaledMetric private var narrowestColumn: CGFloat = 320
    #endif

    var body: some View {
        let stats = campaign.orderedStats
        ScrollView {
            TableColumns(hasStats: !stats.isEmpty, narrowest: narrowestColumn) {
                if let calendar = campaign.calendarSystem, calendar.math.isValid {
                    TodayPanel(calendar: calendar, campaign: campaign).tablePanel(.today)
                }
                SessionPanel(campaign: campaign).tablePanel(.session)
                ReadyPanel(campaign: campaign, notice: $notice).tablePanel(.ready)
                ProgressPanel(campaign: campaign).tablePanel(.progress)
                if !stats.isEmpty, !campaign.orderedPlayers.isEmpty {
                    StatsPanel(players: campaign.orderedPlayers, stats: stats).tablePanel(.stats)
                }
                SharedPanel(campaign: campaign).tablePanel(.shared)
            }
            .frame(maxWidth: 1440)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("Table")
        .toolbar {
            // The sidebar has this button too, whenever it is open.
            if isSidebarHidden {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Note", systemImage: "square.and.pencil") { router.isWritingNote = true }
                        .help("Write down an idea (⇧⌘N)")
                }
            }
        }
        .notice($notice, closesItself: true)
    }

    private var isSidebarHidden: Bool {
        #if os(iOS)
        if sizeClass == .compact { return true }
        #endif
        return router.columns == .detailOnly
    }
}

// MARK: - Today

/// The date, what falls on it, and what is coming.
private struct TodayPanel: View {
    @Bindable var calendar: CalendarSystem
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let today = calendar.currentEpochDay
        Panel("Today") {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(calendar.displayString(forEpochDay: today)).font(.headline)
                    DayDetails(day: today, calendar: calendar)
                }
                Spacer()
                StepButton(title: "Go back a day", systemImage: "minus", isEnabled: true) { move(by: -1) }
                StepButton(title: "Go to the next day", systemImage: "plus", isEnabled: true) { move(by: 1) }
            }
            ForEach(campaign.events(on: today)) { event in
                HStack {
                    Button { router.open(.event(event.id)) } label: {
                        HStack(spacing: 12) {
                            Text(event.name)
                            RowChevron()
                        }
                    }
                    .buttonStyle(.row)
                    ShareMenu(item: event, campaign: campaign)
                }
            }
            if let next = campaign.nextEvent(after: today), let start = next.startEpochDay {
                Button { router.open(.event(next.id)) } label: {
                    HStack {
                        Text("Next: \(next.name)")
                        Spacer()
                        Text(start - today == 1 ? "Tomorrow" : "In \(start - today) days")
                        RowChevron()
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.row)
            }
        } accessory: {
            ShownToPlayersToggle(isShown: $calendar.isDateShared)
                .rowTapTarget()
                .accessibilityHint("Shows the date and the moon on every player's page")
        }
    }

    private func move(by days: Int) {
        modelContext.performUndoable("Change Today's Date") { calendar.currentEpochDay += days }
    }
}

// MARK: - Sharing

/// Handouts made ahead of time. Two taps show one: Share, then who gets it.
private struct ReadyPanel: View {
    let campaign: Campaign
    @Binding var notice: Notice?

    @State private var isShowingAll = false
    @State private var isChoosingNote = false

    var body: some View {
        let handouts = campaign.readyToShare
        Panel("Ready to share") {
            if handouts.isEmpty {
                Text("Handouts you make ahead of time wait here until you share them.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(handouts.prefix(isShowingAll ? .max : ShowAllButton.few)) {
                ReadyRow(handout: $0, campaign: campaign, notice: $notice)
            }
            ShowAllButton(total: handouts.count, isShowingAll: $isShowingAll)
            HStack(spacing: 24) {
                Button("From the Bank…", systemImage: "tray") { isChoosingNote = true }.rowTapTarget()
                NewHandoutButton(owner: nil, campaign: campaign).rowTapTarget()
            }
            .buttonStyle(.borderless)
        }
        .sheet(isPresented: $isChoosingNote) {
            ShareFromBankSheet(campaign: campaign) { notice = .shared($0, in: campaign) }
        }
    }
}

private struct ReadyRow: View {
    let handout: Handout
    let campaign: Campaign
    @Binding var notice: Notice?

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack(spacing: 12) {
            Button { router.open(.handout(handout.id)) } label: {
                HStack(spacing: 12) {
                    HandoutLabel(handout: handout, showsOwner: true)
                    RowChevron()
                }
            }
            .buttonStyle(.row)
            Menu("Share") {
                Button("Party") { share(with: .party) }
                if !campaign.orderedPlayers.isEmpty { Divider() }
                ForEach(campaign.orderedPlayers) { player in
                    Button(player.name) { share(with: .only([player.id])) }
                }
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .menuIndicator(.hidden)
            .fixedSize()
            .rowTapTarget()
            .accessibilityLabel("Share \(handout.name)")
        }
        .recordMenu(for: handout)
    }

    private func share(with audience: Audience) {
        ShareService.setAudience(audience, for: handout, in: campaign, context: modelContext)
        notice = .shared(handout, in: campaign)
    }
}

/// What players can see now, where the GM can add someone or take it back.
private struct SharedPanel: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @State private var isShowingAll = false

    var body: some View {
        let shared = campaign.sharedNow
        Panel("Players can see") {
            if shared.isEmpty {
                Text("Nothing yet.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(shared.prefix(isShowingAll ? .max : ShowAllButton.few)) { entry in
                HStack(spacing: 12) {
                    Button { router.open(.record(entry.item)) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: Destination.record(entry.item).systemImage)
                                .foregroundStyle(.secondary)
                                .frame(width: 24)
                                .accessibilityLabel(Destination.record(entry.item).label)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.item.name)
                                Text(Self.time(entry.date)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            RowChevron()
                        }
                    }
                    .buttonStyle(.row)
                    ShareMenu(item: entry.item, campaign: campaign)
                }
            }
            ShowAllButton(total: shared.count, isShowingAll: $isShowingAll)
        } accessory: {
            Button("Sharing History") { router.open(.shareHistory) }
                .buttonStyle(.borderless)
                .rowTapTarget()
        }
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated, time: .shortened)
    }
}

/// Keeps a long list from pushing the rest of the table off the screen.
private struct ShowAllButton: View {
    static let few = 5

    let total: Int
    @Binding var isShowingAll: Bool

    var body: some View {
        if total > Self.few {
            Button(isShowingAll ? "Show Fewer" : "Show All \(total)") { isShowingAll.toggle() }
                .buttonStyle(.borderless)
                .rowTapTarget()
        }
    }
}

// MARK: - In play

/// Each open thread with its tracks, then the tracks that stand alone.
private struct ProgressPanel: View {
    let campaign: Campaign

    var body: some View {
        let threads = campaign.openThreads
        let tracks = campaign.looseTracks
        Panel("Threads and tracks") {
            if threads.isEmpty, tracks.isEmpty {
                Text("Open threads and the tracks that move them appear here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(threads) { ThreadProgress(thread: $0, campaign: campaign) }
            if !threads.isEmpty, !tracks.isEmpty {
                Text("Other tracks").font(.subheadline).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            }
            ForEach(tracks) { TrackRow(track: $0, campaign: campaign, namesAudience: false) }
        } accessory: {
            NewTrackButton(campaign: campaign).buttonStyle(.borderless).rowTapTarget()
        }
    }
}

private struct ThreadProgress: View {
    let thread: StoryThread
    let campaign: Campaign

    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button { router.open(.thread(thread.id)) } label: {
                    HStack(spacing: 12) {
                        Text(thread.name).fontWeight(.medium)
                        RowChevron()
                    }
                }
                .buttonStyle(.row)
                ShareMenu(item: thread, campaign: campaign, namesAudience: false)
            }
            .recordMenu(for: thread)
            ForEach(thread.activeTracks) { TrackRow(track: $0, campaign: campaign, namesAudience: false) }
        }
    }
}

// MARK: - Players

private struct StatsPanel: View {
    let players: [Player]
    let stats: [Stat]

    var body: some View {
        Panel("Players") {
            ForEach(players) { player in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(player.name).fontWeight(.medium)
                        Text(player.characterName).font(.subheadline).foregroundStyle(.secondary)
                    }
                    StatGrid(player: player, stats: stats)
                    ForEach(stats) { stat in
                        let note = player.line(for: stat).note
                        if !note.isEmpty { Text("\(stat.name): \(note)").font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}
