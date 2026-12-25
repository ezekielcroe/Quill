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
        .controlSize(.small)
        .tint(.seen)
        .fixedSize()
        .rowTapTarget()
        // A tap target can shrink below what it holds.
        .fixedSize()
    }
}

/// Changes who can see something. The label names the players, so the GM can
/// check who has seen it at a glance.
struct ShareMenu: View {
    let item: any Shareable
    let campaign: Campaign
    /// Without names, everybody together is one icon, for rows with little room.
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
            Toggle(player.name, isOn: Binding(get: { audience.kind == .players && audience.includes(player: player.id) }, set: {
                audience = audience.setting(player.id, isIncluded: $0, roster: campaign.roster)
            }))
        }
    }
}

/// Who can see something: a token for each player, or words where there are too
/// many of them. Whatever players can see is teal, on every screen.
struct AudienceLabel: View {
    let audience: Audience
    let campaign: Campaign
    var showsNames = true

    var body: some View {
        let players = campaign.orderedPlayers.filter { audience.includes(player: $0.id) }
        // A Label would be restyled by forms and menus, which hides its text.
        HStack(spacing: 4) {
            if showsTokens, !players.isEmpty, players.count <= (showsNames ? TokenRow.most : 2) {
                TokenRow(players: players, campaign: campaign)
            } else {
                Image(systemName: audience.iconName)
                if showsNames { Text(audience.shortNames(in: campaign)).lineLimit(1) }
            }
        }
        .font(.subheadline)
        // The hierarchical `.secondary` would fade the tint inside a button.
        .foregroundStyle(audience.reachesNobody(in: campaign.roster) ? Color.secondary : Color.seen)
        .accessibilityElement()
        .accessibilityLabel(audience.names(in: campaign))
    }

    /// A Mac menu shows only the first piece of text in its label.
    private var showsTokens: Bool {
        #if os(macOS)
        false
        #else
        true
        #endif
    }
}

extension Shareable {
    /// Teal once a player can see it, and the GM's own colour until then.
    func tint(in campaign: Campaign) -> Color {
        audience.reachesNobody(in: campaign.roster) ? .accent : .seen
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
        let players = playerIDs.intersection(campaign.roster).count
        return kind == .players && players > 2 ? "\(players) players" : names(in: campaign)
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
