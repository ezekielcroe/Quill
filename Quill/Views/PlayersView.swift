import SwiftData
import SwiftUI

/// The people at the table, with whatever the GM tracks for them.
struct PlayersView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isAdding = false
    @State private var shownPlayer: Player?
    /// A table with a maximum fits in this.
    @ScaledMetric private var narrowestCard: CGFloat = 360

    var body: some View {
        let players = campaign.orderedPlayers
        let stats = campaign.orderedStats
        CardPage { fold in
            if players.isEmpty {
                EmptyHint(icon: "person.2", title: "No players yet",
                          message: "Add the people at your table, then share things with each of them.") {
                    Button("Add Player") { isAdding = true }.filledButton()
                }
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    CardColumns(narrowest: narrowestCard, fold: fold) {
                        ForEach(players) { player in
                            PlayerCard(player: player, campaign: campaign, hasTable: !stats.isEmpty) { shownPlayer = player }.card()
                        }
                    }
                    if !stats.isEmpty {
                        Footnote("Every table has the same stats. A value can be a number, a die such as d8 or a few words, and typing -7 over a number takes 7 away. Leave it empty if a player doesn't use it. Players see their own value and max for the stats you show them.")
                    }
                }
            }
            if players.isEmpty || stats.isEmpty {
                Panel("Stats") {
                    StatTable(campaign: campaign, player: nil)
                    Footnote(stats.isEmpty
                             ? "Add whatever you want to keep an eye on, and each player gets a table for it. If they keep their own sheets, leave this empty."
                             : "Each player you add gets a table with these stats.")
                }
            }
        }
        .navigationTitle("Players")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Player", systemImage: "plus") { isAdding = true }
            }
            if !players.isEmpty, !stats.isEmpty {
                ToolbarItem(placement: .secondaryAction) { StatColumnsMenu(campaign: campaign) }
            }
        }
        .sheet(isPresented: $isAdding) {
            NameSheet(title: "Add Player") { name in
                modelContext.performUndoable("Add Player") {
                    let player = Player(name: name)
                    modelContext.insert(player)
                    player.campaign = campaign
                }
            }
        }
        .sheet(item: $shownPlayer) { PlayerCodeSheet(campaign: campaign, player: $0) }
    }
}

private struct Footnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: 640, alignment: .leading).padding(.horizontal, 4)
    }
}

private struct PlayerCard: View {
    let player: Player
    let campaign: Campaign
    let hasTable: Bool
    let onShowCode: () -> Void

    @Environment(TableHost.self) private var host
    @Environment(\.modelContext) private var modelContext
    @State private var isConfirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PlayerToken(player: player, campaign: campaign, isLit: host.isConnected(player))
                VStack(alignment: .leading, spacing: 2) {
                    NameField("Player", for: player, \.name, kind: "Player")
                        .font(.headline)
                    HeldField(text: player.characterName, action: "Rename Character", tidy: \.trimmed) { player.set(\.characterName, to: $0) } field: {
                        TextField("Character", text: $0, prompt: Text("Add a character"))
                    }
                    .font(.story(.subheadline))
                    .foregroundStyle(.secondary)
                }
                .labelsHidden()
                .textFieldStyle(.plain)
                Button("Code for \(player.name)", systemImage: "qrcode", action: onShowCode)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .rowTapTarget()
                Menu("More for \(player.name)", systemImage: "ellipsis.circle") {
                    SendNotesButton(campaign: campaign, player: player)
                    Button("Remove Player…", systemImage: "trash", role: .destructive) { isConfirming = true }
                }
                .rowMenu()
            }
            if hasTable { StatTable(campaign: campaign, player: player) }
        }
        .alert("Remove \(player.name)?", isPresented: $isConfirming) {
            Button("Remove Player", role: .destructive) {
                modelContext.performForGood { modelContext.delete(player) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their link stops working and their stats go too. Notes they have already saved stay with them. You can't undo this.")
        }
    }
}
