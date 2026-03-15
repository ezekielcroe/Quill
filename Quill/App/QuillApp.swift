import SwiftUI
import SwiftData

@main
struct QuillApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [
            Campaign.self,
            TraitGroup.self,
            PropertyDefinition.self,
            EntityType.self,
            EntityInstance.self,
            PropertyValue.self,
            CalendarSystem.self,
            Clock.self,
            CalendarEvent.self,
            ResolutionMechanic.self,
        ])
    }
}

struct RootView: View {
    @State private var activeCampaign: Campaign?

    var body: some View {
        if let campaign = activeCampaign {
            ContentView(campaign: campaign, onClose: { activeCampaign = nil })
        } else {
            CampaignListView(onSelectCampaign: { activeCampaign = $0 })
        }
    }
}
