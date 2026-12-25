import SwiftData
import SwiftUI

/// Where the GM runs the session from: today's date, who is connected, and
/// the tracks and threads in play.
struct TableScreen: View {
    let campaign: Campaign

    @Environment(TableHost.self) private var host

    var body: some View {
        Form {
            Section {
                NavigationLink(value: Destination.session) {
                    LabeledContent {
                        Text(host.isHosting(campaign) ? "\(host.connectedPlayerIDs.count) of \(campaign.activePlayers.count) connected" : "Not hosting")
                    } label: {
                        Label("Session", systemImage: Destination.session.systemImage)
                    }
                }
                NavigationLink(value: Destination.shareHistory) {
                    LabeledContent {
                        if let latest = campaign.shareHistory.first { Text(latest.itemName).lineLimit(1) }
                    } label: {
                        Label("Sharing History", systemImage: Destination.shareHistory.systemImage)
                    }
                }
            }
            if let calendar = campaign.calendarSystem, calendar.math.isValid {
                TodaySection(calendar: calendar)
            }
            TracksSection(campaign: campaign)
            OpenThreadsSection(campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle("Table")
    }
}

private struct TodaySection: View {
    let calendar: CalendarSystem

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section("Today") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(calendar.displayString(forEpochDay: calendar.currentEpochDay)).font(.headline)
                    if let weekday = calendar.math.weekdayName(forEpochDay: calendar.currentEpochDay) {
                        Text(weekday).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Next Day", action: startNextDay).buttonStyle(.borderless).tapTarget()
            }
            Toggle("Players can see the date", isOn: Binding(get: { calendar.isDateShared }, set: { isShared in
                modelContext.performUndoable("Change Visibility") { calendar.isDateShared = isShared }
            }))
        }
    }

    private func startNextDay() {
        modelContext.performUndoable("Change Today's Date") { calendar.currentEpochDay += 1 }
    }
}

private struct TracksSection: View {
    let campaign: Campaign

    var body: some View {
        Section("Tracks") {
            ForEach(tracks) { TrackRow(track: $0, campaign: campaign, showsThread: true) }
            NewTrackButton(campaign: campaign)
        }
    }

    /// Everything in play. Tracks of a thread that is over are left out.
    private var tracks: [Track] {
        campaign.allTracks.active.filter { $0.thread?.isArchived != true && $0.thread?.isResolved != true }
    }
}

private struct OpenThreadsSection: View {
    let campaign: Campaign

    var body: some View {
        let threads = campaign.allThreads.filter { !$0.isArchived && !$0.isResolved }.inOrder
        if !threads.isEmpty {
            Section("Open threads") {
                ForEach(threads) { ThreadRow(thread: $0, campaign: campaign) }
            }
        }
    }
}
