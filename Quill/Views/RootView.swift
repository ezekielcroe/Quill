import SwiftData
import SwiftUI

/// The list of campaigns, or the one that is open. An iPhone goes straight
/// to a campaign's bank, and an iPhone Duo does while it is closed.
struct RootView: View {
    @Query(sort: \Campaign.openedAt, order: .reverse) private var campaigns: [Campaign]
    @Environment(\.modelContext) private var modelContext
    @State private var openCampaignID: UUID?
    @State private var hasUnsavedChange = false
    @State private var isBankOnly = false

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
        content.phoneMode(isBankOnly: $isBankOnly)
        #else
        content
        #endif
    }

    @ViewBuilder private var content: some View {
        if let campaign = shownCampaign {
            CampaignSpace(campaign: campaign, campaigns: campaigns, isBankOnly: isBankOnly, onOpen: open) { openCampaignID = nil }
                .id(campaign.id)
        } else if isBankOnly {
            #if os(iOS)
            PhoneWelcome(onOpen: open)
            #endif
        } else {
            CampaignListView(campaigns: campaigns, onOpen: open)
        }
    }

    /// A phone goes straight to the campaign used last.
    private var shownCampaign: Campaign? {
        campaigns.first { $0.id == openCampaignID } ?? (isBankOnly ? campaigns.first : nil)
    }

    private func open(_ campaign: Campaign) {
        guard campaign.id != openCampaignID else { return }
        modelContext.performWithoutUndo { campaign.openedAt = Date() }
        openCampaignID = campaign.id
    }
}

/// One open campaign. It keeps the GM's place, so closing an iPhone Duo and
/// opening it again goes back to the same screen.
private struct CampaignSpace: View {
    let campaign: Campaign
    let campaigns: [Campaign]
    let isBankOnly: Bool
    let onOpen: (Campaign) -> Void
    let onClose: () -> Void

    @State private var router = Router()

    var body: some View {
        Group {
            #if os(iOS)
            if isBankOnly {
                PhoneBank(campaign: campaign, campaigns: campaigns, router: router, onOpen: onOpen)
                    // Stay with this one if another is opened on the iPad.
                    .onAppear { onOpen(campaign) }
            } else {
                GMCampaignView(campaign: campaign, router: router, onClose: onClose)
            }
            #else
            GMCampaignView(campaign: campaign, router: router, onClose: onClose)
            #endif
        }
        .environment(router)
        .onChange(of: isBankOnly, initial: true) { if isBankOnly { router.leaveForBank() } else { router.comeBack() } }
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
