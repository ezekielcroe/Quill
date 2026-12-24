import SwiftUI
import SwiftData

// MARK: - Campaign List

struct CampaignListView: View {
    let campaigns: [Campaign]
    let onSelect: (Campaign) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var showNewCampaign = false

    private var local: [Campaign] { campaigns.filter { $0.source == .local } }
    private var received: [Campaign] { campaigns.filter { $0.source == .received } }

    var body: some View {
        NavigationStack {
            List {
                if !local.isEmpty {
                    Section("My Campaigns") {
                        ForEach(local, id: \.id) { campaign in
                            row(campaign)
                        }
                    }
                }
                if !received.isEmpty {
                    Section("Received") {
                        ForEach(received, id: \.id) { campaign in
                            row(campaign)
                        }
                    }
                }
            }
            .navigationTitle("Quill")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Campaign", systemImage: "plus") { showNewCampaign = true }
                }
            }
            .sheet(isPresented: $showNewCampaign) {
                NewCampaignSheet(onCreate: onSelect)
            }
            .overlay {
                if local.isEmpty && received.isEmpty {
                    EmptyHint(icon: "book.closed", title: "No campaigns",
                              message: "Create a campaign to begin, or join a session to receive one.")
                }
            }
        }
    }

    private func row(_ campaign: Campaign) -> some View {
        Button {
            onSelect(campaign)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(campaign.name).font(.headline)
                    if campaign.isReadOnly {
                        Text("from \(campaign.sourceHostName ?? "GM")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(campaign.modifiedAt, format: .relative(presentation: .named))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.row)
        .archiveDeleteMenu(
            recordName: campaign.name,
            cascadeNote: "Deletes the campaign and everything in it: entities, threads, events, clocks, images.",
            isArchived: false,
            onArchive: {},
            onDelete: {
                modelContext.performUndoable("Delete Campaign") {
                    modelContext.delete(campaign)
                }
            }
        )
    }
}

// MARK: - New Campaign

struct NewCampaignSheet: View {
    let onCreate: (Campaign) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var descriptionText = ""
    @State private var calendarChoice: CalendarChoice = .gregorian

    enum CalendarChoice: String, CaseIterable, Identifiable {
        case gregorian = "Gregorian (365 days)"
        case blank = "Custom (build later)"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Campaign") {
                    TextField("Name", text: $name)
                    TextField("Description", text: $descriptionText, axis: .vertical)
                        .lineLimit(2...5)
                }
                Section("Calendar") {
                    Picker("Start from", selection: $calendarChoice) {
                        ForEach(CalendarChoice.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    Text("Seven starter event types are added; edit or archive them under Schema.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Campaign")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 380)
        #endif
    }

    private func create() {
        let campaign = modelContext.performUndoable("Create Campaign") {
            let campaign = Campaign(name: name.trimmingCharacters(in: .whitespaces),
                                    description: descriptionText)
            switch calendarChoice {
            case .gregorian: campaign.calendarSystem = CalendarSystem.gregorian()
            case .blank: campaign.calendarSystem = CalendarSystem()
            }
            modelContext.insert(campaign)
            SeedService.seedDefaultEventTypes(into: campaign, context: modelContext)
            return campaign
        }
        dismiss()
        onCreate(campaign)
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    let campaign: Campaign
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                dateCard
                if !activeThreads.isEmpty { threadsCard }
                if !runningClocks.isEmpty { clocksCard }
                recentEventsCard
            }
            .padding()
        }
        .navigationTitle("Dashboard")
    }

    // MARK: Cards

    private var dateCard: some View {
        GroupBox {
            HStack {
                VStack(alignment: .leading) {
                    Text("Current Date").font(.caption).foregroundStyle(.secondary)
                    if let cal = campaign.calendarSystem, let day = cal.currentEpochDay {
                        Text(cal.displayString(forEpochDay: day)).font(.title3.bold())
                        if let weekday = cal.math.weekdayName(forEpochDay: day) {
                            Text(weekday).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("No date set").foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Advance Day", systemImage: "arrow.forward.circle.fill") {
                    modelContext.performUndoable("Advance Date") {
                        campaign.calendarSystem?.advanceCurrentDay()
                        campaign.touch()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            if let calendar = campaign.calendarSystem {
                Toggle("Players can see the date", isOn: Binding(
                    get: { calendar.isDateShared },
                    set: { isShared in
                        modelContext.performUndoable("Change Visibility") { calendar.isDateShared = isShared }
                    }
                ))
            }
        }
    }

    private var threadsCard: some View {
        GroupBox("Active Threads") {
            ForEach(activeThreads.prefix(5), id: \.id) { thread in
                Button {
                    router.navigate(to: .thread(id: thread.id))
                } label: {
                    HStack {
                        Text(thread.name)
                        Spacer()
                        AudienceBadge(audience: thread.audience)
                        if !thread.activeClocks.isEmpty {
                            Text("\(thread.activeClocks.count) ⏱").font(.caption)
                        }
                    }
                }
                .buttonStyle(.row)
                .padding(.vertical, 2)
            }
        }
    }

    private var clocksCard: some View {
        GroupBox("Running Clocks") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(runningClocks, id: \.id) { clock in
                        VStack {
                            ClockFace(clock: clock, size: 56)
                            Text(clock.name).font(.caption).lineLimit(1)
                            Text("\(clock.filledCount)/\(clock.totalSegments)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(width: 90)
                    }
                }
            }
        }
    }

    private var recentEventsCard: some View {
        GroupBox("Recent Events") {
            if recentEvents.isEmpty {
                Text("No events yet. Add them from the Calendar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(recentEvents, id: \.id) { event in
                Button {
                    router.navigate(to: .event(id: event.id))
                } label: {
                    HStack {
                        if let type = event.eventType {
                            Image(systemName: type.iconName)
                                .foregroundStyle(Color(hex: type.colorHex))
                        }
                        Text(event.name)
                        Spacer()
                        if let day = event.startEpochDay, let cal = campaign.calendarSystem {
                            Text(cal.displayString(forEpochDay: day))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.row)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: Data

    private var activeThreads: [StoryThread] {
        campaign.allThreads
            .filter { !$0.isArchived && $0.status == .active }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    private var runningClocks: [ProgressClock] {
        campaign.allClocks
            .filter { !$0.isArchived && !$0.isComplete }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    private var recentEvents: [CalendarEvent] {
        Array(campaign.allEvents
            .filter { !$0.isArchived }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(6))
    }
}
