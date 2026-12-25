import SwiftData
import SwiftUI

/// The people at the table.
struct PlayersView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isAdding = false

    var body: some View {
        Form {
            Section {
                ForEach(campaign.activePlayers) { PlayerRow(player: $0, campaign: campaign) }
            } footer: {
                if !campaign.activePlayers.isEmpty {
                    Text("Each player has a private link. Their code is on the Session screen while you host.")
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Players")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Player", systemImage: "plus") { isAdding = true }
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
        .overlay {
            if campaign.activePlayers.isEmpty {
                EmptyHint(icon: "person.2", title: "No players yet",
                          message: "Add the people at your table, then share things with each of them.") {
                    Button("Add Player") { isAdding = true }
                }
            }
        }
    }
}

private struct PlayerRow: View {
    @Bindable var player: Player
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isConfirming = false

    var body: some View {
        HStack(spacing: 16) {
            TextField("Player", text: $player.name).labelsHidden()
            TextField("Character", text: $player.characterName, prompt: Text("Add a character")).labelsHidden()
            Menu("More for \(player.name)", systemImage: "ellipsis.circle") {
                SendNotesButton(campaign: campaign, player: player)
                Button("Remove Player…", systemImage: "trash", role: .destructive) { isConfirming = true }
            }
            .labelStyle(.iconOnly)
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .rowTapTarget()
        }
        .alert("Remove \(player.name)?", isPresented: $isConfirming) {
            Button("Remove Player", role: .destructive) {
                modelContext.performUndoable("Remove Player") { modelContext.delete(player) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their link stops working. Notes they have already saved stay with them.")
        }
    }
}
