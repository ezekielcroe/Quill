import SwiftData
import SwiftUI

/// Changes who can see something. The label names the players, so the GM can
/// check who has seen it at a glance.
struct ShareMenu<Item: Shareable>: View {
    let item: Item
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let audience = item.audience
        Menu {
            Toggle("GM Only", isOn: choice(.gmOnly))
            Toggle("Party", isOn: choice(.party))
            if !campaign.activePlayers.isEmpty { Divider() }
            ForEach(campaign.activePlayers) { player in
                Toggle(player.name, isOn: membership(of: player.id))
            }
        } label: {
            AudienceLabel(audience: audience, campaign: campaign).tapTarget().accessibilityHidden(true)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .accessibilityLabel("Visible to \(audience.names(in: campaign))")
    }

    private func choice(_ option: Audience) -> Binding<Bool> {
        Binding(get: { item.audience.kind == option.kind }, set: { _ in share(with: option) })
    }

    private func membership(of id: UUID) -> Binding<Bool> {
        Binding(
            get: { item.audience.kind == .players && item.audience.playerIDs.contains(id) },
            set: { isIncluded in
                var ids = item.audience.kind == .players ? item.audience.playerIDs : []
                if isIncluded { ids.insert(id) } else { ids.remove(id) }
                share(with: ids.isEmpty ? .gmOnly : .only(ids))
            }
        )
    }

    private func share(with audience: Audience) {
        ShareService.setAudience(audience, for: item, in: campaign, context: modelContext)
    }
}

/// Who can see something, in words and an icon.
struct AudienceLabel: View {
    let audience: Audience
    let campaign: Campaign

    var body: some View {
        // A Label would be restyled by forms and menus, which hides its text.
        HStack(spacing: 4) {
            Image(systemName: audience.iconName)
            Text(audience.shortNames(in: campaign)).lineLimit(1)
        }
        .font(.subheadline)
        // The hierarchical `.secondary` would fade the tint inside a button.
        .foregroundStyle(audience.kind == .gmOnly ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(.tint))
        .accessibilityElement()
        .accessibilityLabel(audience.names(in: campaign))
    }
}

extension Audience {
    var iconName: String {
        switch kind {
        case .gmOnly: "eye.slash"
        case .party: "person.3"
        case .players: "person"
        }
    }

    /// As `names(in:)`, but "3 players" once the list would crowd a row.
    func shortNames(in campaign: Campaign) -> String {
        kind == .players && playerIDs.count > 2 ? "\(playerIDs.count) players" : names(in: campaign)
    }

    /// "GM Only", "Party", or the players' names.
    func names(in campaign: Campaign) -> String {
        switch kind {
        case .gmOnly: return "GM Only"
        case .party: return "Party"
        case .players:
            let names = campaign.allPlayers.filter { playerIDs.contains($0.id) }.map(\.name).sorted()
            return names.isEmpty ? "Nobody" : names.formatted(.list(type: .and))
        }
    }
}
