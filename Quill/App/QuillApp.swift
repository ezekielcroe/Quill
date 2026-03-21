import SwiftUI
import SwiftData

@main
struct QuillApp: App {
    let modelContainer: ModelContainer

    init() {
        do {
            let schema = Schema([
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
                EventType.self,
            ])

            let configuration = ModelConfiguration(
                "Quill",
                schema: schema,
                cloudKitDatabase: .automatic
            )

            modelContainer = try ModelContainer(
                for: schema,
                configurations: [configuration]
            )
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(modelContainer)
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
