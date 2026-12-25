import SwiftData
import SwiftUI

struct SettingsView: View {
    @Bindable var campaign: Campaign
    let onClose: () -> Void

    @State private var isConfirming = false

    var body: some View {
        Form {
            Section("Campaign") {
                TextField("Name", text: $campaign.name)
                TextField("Description", text: $campaign.campaignDescription, axis: .vertical)
            }
            TagsSection(campaign: campaign)
            if let calendar = campaign.calendarSystem {
                CalendarStructureEditor(calendar: calendar)
            }
            Section {
                Button("Delete Campaign…", role: .destructive) { isConfirming = true }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .campaignDeletion(of: campaign, isConfirming: $isConfirming, beforeDeleting: onClose)
    }
}

extension View {
    /// Asks before deleting a campaign, which takes everything in it.
    func campaignDeletion(of campaign: Campaign, isConfirming: Binding<Bool>,
                          beforeDeleting: @escaping () -> Void = {}) -> some View {
        modifier(CampaignDeletion(campaign: campaign, isConfirming: isConfirming, beforeDeleting: beforeDeleting))
    }
}

private struct CampaignDeletion: ViewModifier {
    let campaign: Campaign
    @Binding var isConfirming: Bool
    let beforeDeleting: () -> Void

    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.alert("Delete “\(campaign.name)”?", isPresented: $isConfirming) {
            Button("Delete Campaign", role: .destructive) {
                beforeDeleting()
                modelContext.performUndoable("Delete Campaign") { modelContext.delete(campaign) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its calendar, threads, handouts, players and notes go too, on all your devices.")
        }
    }
}
