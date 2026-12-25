import SwiftData
import SwiftUI

// MARK: - List

struct CampaignListView: View {
    let campaigns: [Campaign]
    let onOpen: (Campaign) -> Void

    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            Form { ForEach(campaigns) { CampaignRow(campaign: $0, onOpen: onOpen) } }
                .formStyle(.grouped)
                .navigationTitle("Campaigns")
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("New Campaign", systemImage: "plus") { isAdding = true }
                    }
                }
                .sheet(isPresented: $isAdding) { NewCampaignSheet(onCreate: onOpen) }
                .overlay {
                    if campaigns.isEmpty {
                        EmptyHint(icon: "book.closed", title: "No campaigns yet",
                                  message: "A campaign holds the calendar, threads and handouts for one table.") {
                            Button("New Campaign") { isAdding = true }
                        }
                    }
                }
        }
    }
}

private struct CampaignRow: View {
    let campaign: Campaign
    let onOpen: (Campaign) -> Void

    @State private var isConfirming = false

    var body: some View {
        Button {
            onOpen(campaign)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(campaign.name).font(.headline)
                    Text("Opened \(campaign.openedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.row)
        .contextMenu {
            Button("Delete…", systemImage: "trash", role: .destructive) { isConfirming = true }
        }
        .campaignDeletion(of: campaign, isConfirming: $isConfirming)
    }
}

// MARK: - New

struct NewCampaignSheet: View {
    let onCreate: (Campaign) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isNaming: Bool
    @State private var usesEarthCalendar = true

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .focused($isNaming)
                    .onAppear { isNaming = true }
                Picker("Calendar", selection: $usesEarthCalendar) {
                    Text("January to December").tag(true)
                    Text("My own months").tag(false)
                }
                .pickerStyle(.inline)
            }
            .formStyle(.grouped)
            .navigationTitle("New Campaign")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create).disabled(trimmed.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 280)
        #endif
    }

    private func create() {
        let campaign = Campaign(name: trimmed)
        modelContext.performUndoable("New Campaign") {
            modelContext.insert(campaign)
            campaign.calendarSystem = usesEarthCalendar ? .gregorian() : CalendarSystem()
        }
        dismiss()
        onCreate(campaign)
    }
}
