#if os(iOS)
import SwiftUI

/// Quill on an iPhone: the bank of one campaign, for writing ideas down
/// wherever the GM is. Everything else happens on an iPad or Mac.
struct PhoneView: View {
    /// Last opened first.
    let campaigns: [Campaign]
    let openCampaignID: UUID?
    let onOpen: (Campaign) -> Void

    @State private var isAdding = false

    var body: some View {
        Group {
            if let campaign = campaigns.first(where: { $0.id == openCampaignID }) ?? campaigns.first {
                PhoneBank(campaign: campaign) {
                    Menu("Campaigns", systemImage: "book.closed") {
                        ForEach(campaigns) { option in
                            Toggle(option.name, isOn: Binding(get: { option.id == campaign.id }, set: { _ in onOpen(option) }))
                        }
                        Divider()
                        Button("New Campaign…", systemImage: "plus") { isAdding = true }
                    }
                }
                .id(campaign.id)
                // Stay with this one if another is opened on the iPad.
                .onAppear { if openCampaignID == nil { onOpen(campaign) } }
            } else {
                EmptyHint(icon: "book.closed", title: "No campaigns yet",
                          message: "Campaigns from your iPad or Mac appear here through iCloud. You can also start one now.") {
                    Button("New Campaign") { isAdding = true }
                }
            }
        }
        .sheet(isPresented: $isAdding) { NewCampaignSheet(onCreate: onOpen) }
    }
}

private struct PhoneBank<CampaignMenu: View>: View {
    let campaign: Campaign
    @ViewBuilder let campaignMenu: CampaignMenu

    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            BankView(campaign: campaign)
                .undoButton()
                .toolbar { ToolbarItem(placement: .topBarLeading) { campaignMenu } }
                .navigationDestination(for: Destination.self) { destination in
                    if case .note(let id) = destination {
                        RecordScreen(record: campaign.notes?.first { $0.id == id }) {
                            NoteDetailView(note: $0, campaign: campaign)
                        }
                    }
                }
        }
        .environment(router)
        .environment(\.isBankOnly, true)
    }
}
#endif
