import SwiftUI
import SwiftData

/// The root view showing all campaigns.
struct CampaignListView: View {
    var onSelectCampaign: (Campaign) -> Void = { _ in }
    @Query(sort: \Campaign.modifiedAt, order: .reverse) private var campaigns: [Campaign]
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewCampaign = false
    @State private var showingJoinSession = false
    @State private var campaignToDelete: Campaign?
    @State private var syncMonitor = CloudSyncMonitor()

    var body: some View {
        NavigationStack {
            Group {
                if campaigns.isEmpty {
                    emptyCampaignView
                } else {
                    campaignList
                }
            }
            .navigationTitle("Quill")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showingNewCampaign = true
                        } label: {
                            Label("New Campaign", systemImage: "plus")
                        }

                        Button {
                            showingJoinSession = true
                        } label: {
                            Label("Join Session", systemImage: "antenna.radiowaves.left.and.right")
                        }

                        ImportCampaignButton()
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }

                ToolbarItem(placement: .status) {
                    SyncStatusBadge(syncMonitor: syncMonitor)
                }
            }
            .sheet(isPresented: $showingNewCampaign) {
                CampaignWizardView()
            }
            .sheet(isPresented: $showingJoinSession) {
                P2PBrowseView()
            }
            .confirmationDialog(
                "Delete Campaign",
                isPresented: .init(
                    get: { campaignToDelete != nil },
                    set: { if !$0 { campaignToDelete = nil } }
                ),
                presenting: campaignToDelete
            ) { campaign in
                Button("Delete \"\(campaign.name)\"", role: .destructive) {
                    modelContext.delete(campaign)
                    campaignToDelete = nil
                }
                Button("Cancel", role: .cancel) {
                    campaignToDelete = nil
                }
            } message: { campaign in
                Text("This will permanently delete \"\(campaign.name)\" and all its entities, events, and clocks. This cannot be undone.")
            }
        }
    }

    private var campaignList: some View {
        List {
            Section {
                ForEach(localCampaigns) { campaign in
                    Button {
                        onSelectCampaign(campaign)
                    } label: {
                        CampaignRow(campaign: campaign)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            campaignToDelete = campaign
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                if !receivedCampaigns.isEmpty {
                    Text("My Campaigns")
                }
            }

            if !receivedCampaigns.isEmpty {
                Section("Received") {
                    ForEach(receivedCampaigns) { campaign in
                        Button {
                            onSelectCampaign(campaign)
                        } label: {
                            CampaignRow(campaign: campaign)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var emptyCampaignView: some View {
        VStack(spacing: 16) {
            Image(systemName: "book.closed")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("No Campaigns")
                .font(.title2.weight(.semibold))
            Text("Create your first campaign to start building your world.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showingNewCampaign = true
            } label: {
                Label("New Campaign", systemImage: "plus")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private var localCampaigns: [Campaign] {
        campaigns.filter { $0.source == .local }
    }

    private var receivedCampaigns: [Campaign] {
        campaigns.filter { $0.source == .received }
    }
}

// MARK: - Sync Status Badge

/// Compact iCloud sync indicator for the toolbar.
struct SyncStatusBadge: View {
    let syncMonitor: CloudSyncMonitor

    var body: some View {
        HStack(spacing: 5) {
            Group {
                switch syncMonitor.state {
                case .idle:
                    Image(systemName: "icloud")
                        .foregroundStyle(.secondary)
                case .syncing:
                    ProgressView()
                        .controlSize(.mini)
                case .succeeded:
                    Image(systemName: "checkmark.icloud.fill")
                        .foregroundStyle(.green)
                case .failed:
                    Image(systemName: "exclamationmark.icloud")
                        .foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .imageScale(.medium)

            if case .failed(let error) = syncMonitor.state {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .frame(maxWidth: 120)
            } else if case .syncing = syncMonitor.state {
                Text("Syncing")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .help(syncMonitor.statusText)
    }
}

// MARK: - Campaign Row

struct CampaignRow: View {
    let campaign: Campaign

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(campaign.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                if campaign.isReadOnly {
                    Label("Received", systemImage: "eye")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.tertiary, in: Capsule())
                }
            }

            HStack(spacing: 12) {
                if !campaign.allEntityTypes.isEmpty {
                    Label("\(campaign.allEntityInstances.count) entities", systemImage: "person.3")
                }
                Label("\(campaign.allEvents.count) events", systemImage: "calendar")
                if campaign.allClocks.contains(where: { !$0.isComplete }) {
                    Label("\(campaign.allClocks.filter { !$0.isComplete }.count) clocks", systemImage: "clock.fill")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            if !campaign.campaignDescription.isEmpty {
                Text(campaign.campaignDescription)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - New Campaign

struct NewCampaignView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var useGregorianCalendar = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Campaign Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section("Calendar") {
                    Toggle("Start with Gregorian calendar", isOn: $useGregorianCalendar)
                    if !useGregorianCalendar {
                        Text("You can define a custom calendar after creation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("New Campaign")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { createCampaign() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 250)
        #endif
    }

    private func createCampaign() {
        let campaign = Campaign(name: name.trimmingCharacters(in: .whitespaces), description: description)
        modelContext.insert(campaign)

        if useGregorianCalendar {
            let calendar = CalendarSystem.gregorian()
            calendar.campaign = campaign
            campaign.calendarSystem = calendar
            modelContext.insert(calendar)
        }

        // Seed default event types
        for preset in EventType.defaultPresets() {
            preset.campaign = campaign
            modelContext.insert(preset)
        }

        dismiss()
    }
}

// MARK: - Campaign Settings

struct CampaignSettingsView: View {
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var syncMonitor = CloudSyncMonitor()

    var body: some View {
        Form {
            Section("Campaign Info") {
                TextField("Name", text: $campaign.name)
                TextField("Description", text: $campaign.campaignDescription, axis: .vertical)
                    .lineLimit(3...8)
            }

            Section("Schema Summary") {
                LabeledContent("Trait Groups", value: "\(campaign.allTraitGroups.count)")
                LabeledContent("Entity Types", value: "\(campaign.allEntityTypes.count)")
                LabeledContent("Entities", value: "\(campaign.allEntityInstances.count)")
                LabeledContent("Event Types", value: "\(campaign.allEventTypes.count)")
            }

            Section("Info") {
                LabeledContent("Created", value: campaign.createdAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Last Modified", value: campaign.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Source", value: campaign.isReadOnly ? "Received" : "Local")
            }

            Section("Sync") {
                HStack(spacing: 8) {
                    Image(systemName: syncMonitor.iconName)
                        .foregroundStyle(syncIconColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("iCloud")
                            .font(.subheadline)
                        Text(syncMonitor.statusText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let lastSync = syncMonitor.lastSyncDate {
                    LabeledContent("Last Synced", value: lastSync.formatted(date: .abbreviated, time: .shortened))
                }

                if syncMonitor.hasError, let error = syncMonitor.lastError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .font(.caption)
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Settings")
    }

    private var syncIconColor: Color {
        switch syncMonitor.state {
        case .idle: .secondary
        case .syncing: .accentColor
        case .succeeded: .green
        case .failed: .orange
        }
    }
}
