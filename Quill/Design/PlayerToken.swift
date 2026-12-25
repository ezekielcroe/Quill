import SwiftUI

/// A player as a piece on the table: the outline of a die with their initial.
/// Teal means that they can see something, or are connected.
struct PlayerToken: View {
    let player: Player
    let campaign: Campaign
    var isLit = true

    @ScaledMetric private var size: CGFloat = 26

    var body: some View {
        Text(campaign.initials(of: player))
            .font(.caption.weight(.semibold))
            .minimumScaleFactor(0.8)
            .foregroundStyle(isLit ? Color.panel : Color.secondary)
            .frame(width: size, height: size)
            .background {
                if isLit { Polygon(sides: 6).fill(Color.seen) } else { Polygon(sides: 6).inset(by: 0.75).stroke(.tertiary, lineWidth: 1.5) }
            }
            .accessibilityHidden(true)
    }
}

/// The players who can see something, side by side.
struct TokenRow: View {
    let players: [Player]
    let campaign: Campaign

    /// More than this would crowd the name beside it.
    static let most = 5

    var body: some View {
        HStack(spacing: -2) {
            ForEach(players) { PlayerToken(player: $0, campaign: campaign) }
        }
    }
}

extension Campaign {
    /// The player's first letter, or two if somebody shares it.
    func initials(of player: Player) -> String {
        let name = player.name.trimmed
        let isShared = (players ?? []).contains { $0.id != player.id && $0.name.trimmed.prefix(1).lowercased() == name.prefix(1).lowercased() }
        return name.isEmpty ? "?" : name.prefix(1).uppercased() + (isShared ? name.dropFirst().prefix(1).lowercased() : "")
    }
}
