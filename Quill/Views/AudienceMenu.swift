import SwiftData
import SwiftUI

/// Shows one detail, such as a reason or a stat, to whoever may see the rest.
struct ShownToPlayersToggle: View {
    @Binding var isShown: Bool

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        // Open player pages follow saves, so hiding something saves at once.
        Toggle(isOn: Binding(get: { isShown }, set: { newValue in
            modelContext.performUndoable("Change Visibility") { isShown = newValue }
        })) {
            // A Label would take the form's own layout for icons.
            HStack(spacing: 6) {
                Image(systemName: isShown ? "eye" : "eye.slash").accessibilityHidden(true)
                Text(isShown ? "Shown to players" : "Show to players")
            }
        }
        .toggleStyle(.button)
        .fixedSize()
    }
}

/// Changes who can see something. The label names the players, so the GM can
/// check who has seen it at a glance.
struct ShareMenu: View {
    let item: any Shareable
    let campaign: Campaign
    /// Without names, only the icon shows, for rows with little room.
    var namesAudience = true

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let audience = Binding(get: { item.audience }, set: {
            ShareService.setAudience($0, for: item, in: campaign, context: modelContext)
        })
        Menu {
            Toggle("GM Only", isOn: choice(.gmOnly, in: audience))
            Toggle("Party", isOn: choice(.party, in: audience))
            if !campaign.orderedPlayers.isEmpty { Divider() }
            PlayerToggles(audience: audience, campaign: campaign)
        } label: {
            AudienceLabel(audience: item.audience, campaign: campaign, showsNames: namesAudience).tapTarget().accessibilityHidden(true)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .fixedSize()
        .accessibilityLabel("Visible to \(item.audience.names(in: campaign))")
    }

    private func choice(_ option: Audience, in audience: Binding<Audience>) -> Binding<Bool> {
        Binding(get: { audience.wrappedValue.kind == option.kind }, set: { _ in audience.wrappedValue = option })
    }
}

/// A switch for each player. With none chosen, only the GM can see it.
struct PlayerToggles: View {
    @Binding var audience: Audience
    let campaign: Campaign

    var body: some View {
        ForEach(campaign.orderedPlayers) { player in
            Toggle(player.name, isOn: Binding(get: { chosen.contains(player.id) }, set: { isIncluded in
                var ids = chosen
                if isIncluded { ids.insert(player.id) } else { ids.remove(player.id) }
                audience = ids.isEmpty ? .gmOnly : .only(ids)
            }))
        }
    }

    private var chosen: Set<UUID> { audience.kind == .players ? audience.playerIDs : [] }
}

/// Who can see something, in words and an icon.
struct AudienceLabel: View {
    let audience: Audience
    let campaign: Campaign
    var showsNames = true

    var body: some View {
        // A Label would be restyled by forms and menus, which hides its text.
        HStack(spacing: 4) {
            Image(systemName: audience.iconName)
            if showsNames { Text(audience.shortNames(in: campaign)).lineLimit(1) }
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
            let names = campaign.orderedPlayers.filter { playerIDs.contains($0.id) }.map(\.name).sorted()
            return names.isEmpty ? "Nobody" : names.formatted(.list(type: .and))
        }
    }
}
