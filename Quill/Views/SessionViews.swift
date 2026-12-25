import SwiftUI
import SwiftData

// MARK: - Roster

struct RosterView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showNewPlayer = false

    var body: some View {
        List {
            Section {
                ForEach(campaign.activePlayers) { player in
                    PlayerRow(player: player, campaign: campaign)
                }
            } footer: {
                Text("Each player has a private link. Their code is on the Session screen while you host.")
            }
        }
        .navigationTitle("Players")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Player", systemImage: "plus") { showNewPlayer = true }
            }
        }
        .sheet(isPresented: $showNewPlayer) {
            NamePromptSheet(title: "Add Player") { name in
                modelContext.performUndoable("Add Player") {
                    let player = Player(name: name)
                    player.campaign = campaign
                    modelContext.insert(player)
                }
            }
        }
        .overlay {
            if campaign.activePlayers.isEmpty {
                EmptyHint(icon: "person.3", title: "No players",
                          message: "Add the people at your table, then share notes with each of them.")
            }
        }
    }
}

struct PlayerRow: View {
    @Bindable var player: Player
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isConfirmingRemoval = false

    var body: some View {
        HStack {
            Circle().fill(Color(hex: player.colorHex)).frame(width: 12, height: 12)
            TextField("Name", text: $player.name)
            Menu("More for \(player.name)", systemImage: "ellipsis.circle") {
                SendNotesButton(campaign: campaign, player: player)
                Button("Remove Player…", systemImage: "trash", role: .destructive) {
                    isConfirmingRemoval = true
                }
            }
            .labelStyle(.iconOnly)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .confirmationDialog("Remove \(player.name)?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
            Button("Remove Player", role: .destructive) {
                modelContext.performUndoable("Remove Player") {
                    modelContext.delete(player)
                }
            }
        } message: {
            Text("Their link stops working. Notes they have already saved stay with them.")
        }
    }
}

// MARK: - Browse Sessions (player side)

/// Not a sheet: a destination in the campaign list. Closing it never tears
/// the session down; the coordinator is app-scoped and keeps the
/// connection after joining.
struct BrowseSessionsView: View {
    let onReceived: (Campaign) -> Void

    @Environment(SessionCoordinator.self) private var session
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        List {
            Section {
                switch session.state {
                case .browsing:
                    Label("Looking for nearby sessions…", systemImage: "dot.radiowaves.left.and.right")
                        .foregroundStyle(.secondary)
                case .connected:
                    Label("Connected — waiting for the GM to push", systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                default:
                    Button("Start Browsing", systemImage: "dot.radiowaves.left.and.right") {
                        session.startBrowsing(modelContext: modelContext)
                    }
                }
            }
            if !session.discoveredSessions.isEmpty {
                Section("Nearby Sessions") {
                    ForEach(session.discoveredSessions) { discovered in
                        Button {
                            session.joinSession(discovered)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(discovered.campaignName)
                                Text("hosted by \(discovered.hostName)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            if let error = session.lastError {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Join Session")
        .onAppear {
            if session.state == .idle {
                session.startBrowsing(modelContext: modelContext)
            }
        }
        .onChange(of: session.lastReceiveResult?.campaign.id) {
            if let campaign = session.lastReceiveResult?.campaign {
                onReceived(campaign)
            }
        }
    }
}

// MARK: - Campaign Settings

struct CampaignSettingsView: View {
    @Bindable var campaign: Campaign
    let onClose: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var confirmingDelete = false

    var body: some View {
        Form {
            Section("Campaign") {
                TextField("Name", text: $campaign.name)
                TextField("Description", text: $campaign.campaignDescription, axis: .vertical)
            }
            if let calendar = campaign.calendarSystem {
                CalendarStructureEditor(calendar: calendar)
            }
            Section("Defaults") {
                Button("Restore Default Event Types") {
                    modelContext.performUndoable("Restore Default Event Types") {
                        SeedService.seedDefaultEventTypes(into: campaign, context: modelContext)
                    }
                }
                Text("Re-adds any missing starter event types. Existing ones are never duplicated.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Button("Delete Campaign…", role: .destructive) { confirmingDelete = true }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .confirmationDialog("Delete \(campaign.name)?",
                            isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive) {
                modelContext.performUndoable("Delete Campaign") {
                    modelContext.delete(campaign)
                }
                onClose()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes the campaign and everything in it: entities, threads, events, clocks, and images. This syncs to your other devices.")
        }
    }
}

// MARK: - Calendar Structure Editor

struct CalendarStructureEditor: View {
    @Bindable var calendar: CalendarSystem
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section("Calendar Structure") {
            TextField("Epoch name (e.g. AD)", text: $calendar.epochName)
            Stepper("Starting year: \(calendar.startingYear)",
                    value: $calendar.startingYear, in: -10000...10000)

            DisclosureGroup("Months (\(calendar.months.count))") {
                ForEach(Array(calendar.months.enumerated()), id: \.element.id) { index, month in
                    HStack {
                        TextField("Name", text: monthNameBinding(index))
                        Stepper("\(month.dayCount)d", value: monthDaysBinding(index), in: 1...100)
                            .fixedSize()
                        Button("Remove", systemImage: "minus.circle") { removeMonth(at: index) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Button("Add Month", systemImage: "plus") { addMonth() }
            }

            DisclosureGroup("Weekdays (\(calendar.weekDays.count))") {
                ForEach(Array(calendar.weekDays.enumerated()), id: \.element.id) { index, _ in
                    HStack {
                        TextField("Name", text: weekdayNameBinding(index))
                        Button("Remove", systemImage: "minus.circle") { removeWeekday(at: index) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Button("Add Weekday", systemImage: "plus") { addWeekday() }
            }

            Text("Dates are stored as absolute days, so structure edits re-label existing events instead of corrupting them.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // Months

    private func monthNameBinding(_ index: Int) -> Binding<String> {
        Binding(get: { calendar.months.indices.contains(index) ? calendar.months[index].name : "" },
                set: { new in
                    var months = calendar.months
                    guard months.indices.contains(index) else { return }
                    months[index].name = new
                    calendar.months = months
                })
    }

    private func monthDaysBinding(_ index: Int) -> Binding<Int> {
        Binding(get: { calendar.months.indices.contains(index) ? calendar.months[index].dayCount : 30 },
                set: { new in
                    modelContext.performUndoable("Edit Calendar") {
                        var months = calendar.months
                        guard months.indices.contains(index) else { return }
                        months[index].dayCount = new
                        calendar.months = months
                    }
                })
    }

    private func addMonth() {
        modelContext.performUndoable("Add Month") {
            var months = calendar.months
            months.append(CalendarMonth(name: "Month \(months.count + 1)", dayCount: 30, sortOrder: months.count))
            calendar.months = months
        }
    }

    private func removeMonth(at index: Int) {
        modelContext.performUndoable("Remove Month") {
            var months = calendar.months
            guard months.indices.contains(index) else { return }
            months.remove(at: index)
            for i in months.indices { months[i].sortOrder = i }
            calendar.months = months
        }
    }

    // Weekdays

    private func weekdayNameBinding(_ index: Int) -> Binding<String> {
        Binding(get: { calendar.weekDays.indices.contains(index) ? calendar.weekDays[index].name : "" },
                set: { new in
                    var days = calendar.weekDays
                    guard days.indices.contains(index) else { return }
                    days[index].name = new
                    calendar.weekDays = days
                })
    }

    private func addWeekday() {
        modelContext.performUndoable("Add Weekday") {
            var days = calendar.weekDays
            days.append(WeekDay(name: "Day \(days.count + 1)", sortOrder: days.count))
            calendar.weekDays = days
        }
    }

    private func removeWeekday(at index: Int) {
        modelContext.performUndoable("Remove Weekday") {
            var days = calendar.weekDays
            guard days.indices.contains(index) else { return }
            days.remove(at: index)
            for i in days.indices { days[i].sortOrder = i }
            calendar.weekDays = days
        }
    }
}
