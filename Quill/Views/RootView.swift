import SwiftData
import SwiftUI

/// The list of campaigns, or the one that is open. An iPhone goes straight
/// to a campaign's bank.
struct RootView: View {
    @Query(sort: \Campaign.openedAt, order: .reverse) private var campaigns: [Campaign]
    @Environment(\.modelContext) private var modelContext
    @State private var openCampaignID: UUID?
    @State private var hasUnsavedChange = false

    var body: some View {
        screen
            .onReceive(NotificationCenter.default.publisher(for: .saveFailed)) { _ in hasUnsavedChange = true }
            .alert("Your last change isn't saved", isPresented: $hasUnsavedChange) {
                // Once this alert has closed, or it couldn't open again.
                Button("Try Again") { Task { modelContext.saveChanges() } }
                Button("Not Now", role: .cancel) {}
            } message: {
                Text("This device may be out of storage. Free some up, then try again before you close Quill.")
            }
    }

    @ViewBuilder private var screen: some View {
        #if os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            PhoneView(campaigns: campaigns, openCampaignID: openCampaignID, onOpen: open)
        } else {
            library
        }
        #else
        library
        #endif
    }

    @ViewBuilder private var library: some View {
        if let campaign = campaigns.first(where: { $0.id == openCampaignID }) {
            GMCampaignView(campaign: campaign) { openCampaignID = nil }
        } else {
            CampaignListView(campaigns: campaigns, onOpen: open)
        }
    }

    private func open(_ campaign: Campaign) {
        modelContext.performWithoutUndo { campaign.openedAt = Date() }
        openCampaignID = campaign.id
    }
}

/// In place of everything else, when the stored campaigns can't be read.
struct CannotOpenView: View {
    let error: any Error

    var body: some View {
        EmptyHint(icon: "externaldrive.badge.exclamationmark", title: "Quill can't open your campaigns",
                  message: "They are still on this device. Check that it has free storage, then close Quill and open it again.") {
            ShareLink("Send Error Details…", item: String(describing: error))
        }
    }
}
