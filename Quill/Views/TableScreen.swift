import SwiftData
import SwiftUI

/// Where the GM runs the session from. Everything a session needs is here,
/// in as many columns as the window has room for.
struct TableScreen: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @State private var notice: Notice?
    // The width grows with the text size, so large text gets fewer columns.
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric private var narrowestColumn: CGFloat = 296
    #else
    @ScaledMetric private var narrowestColumn: CGFloat = 320
    #endif

    var body: some View {
        let hasStats = campaign.hasStatsToShow
        CardPage { fold in
            TableColumns(hasStats: hasStats, narrowest: narrowestColumn, fold: fold) {
                if let calendar = campaign.usableCalendar {
                    TodayCard(calendar: calendar, campaign: campaign).tablePanel(.today)
                }
                SessionPanel(campaign: campaign).tablePanel(.session)
                ReadyPanel(campaign: campaign, notice: $notice).tablePanel(.ready)
                ProgressPanel(campaign: campaign).tablePanel(.progress)
                if hasStats { StatsPanel(campaign: campaign).tablePanel(.stats) }
                SharedPanel(campaign: campaign).tablePanel(.shared)
            }
        }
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
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 24) { makers }
                VStack(alignment: .leading, spacing: 20) { makers }.padding(.vertical, 4)
            }
            .lineLimit(1)
            .buttonStyle(.borderless)
        }
        .sheet(isPresented: $isChoosingNote) {
            ShareFromBankSheet(campaign: campaign) { notice = .shared($0, in: campaign) }
        }
    }

    @ViewBuilder private var makers: some View {
        Button("From the Bank…", systemImage: "tray") { isChoosingNote = true }.rowTapTarget()
        NewHandoutButton(owner: nil, campaign: campaign).rowTapTarget()
    }
}

private struct ReadyRow: View {
    let handout: Handout
    let campaign: Campaign
    @Binding var notice: Notice?

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack(spacing: 12) {
            RowLink(to: .handout(handout.id)) {
                HandoutLabel(handout: handout, campaign: campaign, showsOwner: true)
            }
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
                let destination = Destination.record(entry.item)
                HStack(spacing: 12) {
                    RowLink(to: destination) {
                        Image(systemName: destination.systemImage)
                            .foregroundStyle(Color.seen)
                            .frame(width: 24)
                            .accessibilityLabel(destination.label)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.item.name).font(.story(.body))
                            Text(Self.time(entry.date)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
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
            ForEach(threads) { ThreadCard(thread: $0, campaign: campaign) }
            if !threads.isEmpty, !tracks.isEmpty {
                Text("Other tracks").font(.subheadline).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            }
            ForEach(tracks) { TrackRow(track: $0, campaign: campaign) }
        } accessory: {
            NewTrackButton(campaign: campaign).buttonStyle(.borderless).rowTapTarget()
        }
    }
}

// MARK: - Players

private struct StatsPanel: View {
    let campaign: Campaign

    @Environment(TableHost.self) private var host

    var body: some View {
        let stats = campaign.orderedStats
        Panel("Players") {
            ForEach(campaign.orderedPlayers) { player in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        PlayerToken(player: player, campaign: campaign, isLit: host.isConnected(player))
                        Text(player.name).font(.headline)
                        Text(player.characterName).font(.story(.subheadline)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    StatSummary(player: player, stats: stats)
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
