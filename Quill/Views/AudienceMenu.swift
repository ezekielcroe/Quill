import SwiftUI
import SwiftData

/// The control for changing who can see something. The label names the
/// players, so a GM can check who has seen it at a glance.
struct AudienceMenu: View {
    let audience: Audience
    let campaign: Campaign
    /// For a section: what it goes back to without a setting of its own.
    var usual: (audience: Audience, isUsed: Bool, reset: () -> Void)?
    let onChange: (Audience) -> Void

    var body: some View {
        Menu {
            if let usual {
                Toggle("Usual Setting (\(usual.audience.names(in: campaign)))",
                       isOn: Binding(get: { usual.isUsed }, set: { _ in usual.reset() }))
                Divider()
            }
            Toggle("GM Only", isOn: choice(.gmOnly))
            Toggle("Party", isOn: choice(.party))
            if !players.isEmpty { Divider() }
            ForEach(players, id: \.id) { player in
                Toggle(player.name, isOn: membership(of: player.id))
            }
        } label: {
            AudienceBadge(audience: audience, text: audience.names(in: campaign))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Visible to \(audience.names(in: campaign))")
    }

    private var players: [Player] {
        campaign.allPlayers.filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }
    }

    private func choice(_ option: Audience) -> Binding<Bool> {
        Binding(get: { audience.kind == option.kind }, set: { _ in onChange(option) })
    }

    private func membership(of id: UUID) -> Binding<Bool> {
        Binding(
            get: { audience.kind == .players && audience.playerIDs.contains(id) },
            set: { isIncluded in
                var ids = audience.kind == .players ? audience.playerIDs : []
                if isIncluded { ids.insert(id) } else { ids.remove(id) }
                onChange(ids.isEmpty ? .gmOnly : .only(ids))
            }
        )
    }
}

/// An `AudienceMenu` for anything shareable.
struct ShareMenu<Item: Shareable>: View {
    let item: Item
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        AudienceMenu(audience: item.audience, campaign: campaign) { audience in
            ShareService.setAudience(audience, for: item, in: campaign, context: modelContext)
        }
    }
}

extension Audience {
    /// "GM Only", "Party", or the players' names.
    func names(in campaign: Campaign) -> String {
        guard kind == .players else { return displayName }
        let names = campaign.allPlayers.filter { playerIDs.contains($0.id) }.map(\.name).sorted()
        return names.isEmpty ? "Nobody" : names.formatted(.list(type: .and))
    }
}
