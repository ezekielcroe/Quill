import SwiftUI
import SwiftData

/// Starts and ends a session, and lets each player in.
struct SessionPanel: View {
    let campaign: Campaign

    @Environment(TableHost.self) private var host
    @Environment(Router.self) private var router
    @State private var shownPlayer: Player?

    var body: some View {
        Panel("Session") {
            if host.isHosting(campaign) {
                hostingRows
            } else if campaign.orderedPlayers.isEmpty {
                Text("Add the people at your table, and each can follow along on a phone.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Add Players", systemImage: "person.badge.plus") { router.root = .players }
                    .buttonStyle(.borderless)
                    .rowTapTarget()
            } else {
                startRow
            }
        } accessory: {
            if host.isHosting(campaign) { menu }
        }
        .sheet(item: $shownPlayer) { player in
            NavigationStack { PlayerCodeView(campaign: campaign, player: player) }
        }
    }

    private var startRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if let other = host.campaign {
                    Text("You're hosting “\(other.name)”. Starting here ends that session.")
                } else {
                    Text("Players join by scanning a code. They need to be on the same Wi\u{2011}Fi as this device.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Button("Start Hosting", systemImage: "antenna.radiowaves.left.and.right") { host.start(campaign) }
                .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var hostingRows: some View {
        switch host.state {
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
            Button("Try Again", systemImage: "arrow.clockwise") { host.start(campaign) }
                .buttonStyle(.borderless)
                .rowTapTarget()
        case .starting, .stopped:
            Text("Starting…").foregroundStyle(.secondary)
        case .ready:
            if host.addresses.isEmpty {
                Label("This device isn't on a network. Join Wi\u{2011}Fi or turn on Personal Hotspot, and the codes will appear.",
                      systemImage: "wifi.slash")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(campaign.orderedPlayers) { player in
                    SessionPlayer(player: player, isConnected: host.connectedPlayerIDs.contains(player.id)) {
                        shownPlayer = player
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var menu: some View {
        @Bindable var host = host
        return Menu("Session options", systemImage: "ellipsis.circle") {
            if host.addresses.count > 1 {
                Picker("Network", selection: $host.address) {
                    ForEach(host.addresses) { Text($0.name).tag(Optional($0)) }
                }
                .pickerStyle(.menu)
            }
            Button("Stop Hosting", systemImage: "stop.circle", role: .destructive) { host.stop() }
        }
        .rowMenu()
    }
}

/// Whether a player has the page open. Opens their code.
private struct SessionPlayer: View {
    let player: Player
    let isConnected: Bool
    let onShowCode: () -> Void

    var body: some View {
        Button(action: onShowCode) {
            HStack(spacing: 8) {
                Image(systemName: isConnected ? "checkmark.circle.fill" : "qrcode")
                    .foregroundStyle(isConnected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(player.name).lineLimit(1)
                    Text(isConnected ? "Connected" : "Show code").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .frame(minHeight: 44)
        }
        .buttonStyle(.row)
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(.separator) }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Code for \(player.name)")
        .accessibilityValue(isConnected ? "Connected" : "Not connected")
        .accessibilityAction(.default, onShowCode)
    }
}

// MARK: - Player code

/// One player's code, large enough to scan across a table.
struct PlayerCodeView: View {
    let campaign: Campaign
    let player: Player

    @Environment(TableHost.self) private var host
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingReset = false

    var body: some View {
        VStack(spacing: 16) {
            if let link = host.link(for: player) {
                QRCode(text: link.absoluteString, label: "Code for \(player.name)")
                    .frame(maxWidth: 360, maxHeight: 360)
                Text(host.connectedPlayerIDs.contains(player.id)
                     ? "\(player.name) is connected."
                     : "Scan this with \(player.name)'s phone camera.")
                    .font(.headline)
                Text(link.absoluteString)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
            } else {
                EmptyHint(icon: "qrcode", title: "No code right now",
                          message: "Codes appear while you host and this device is on a network.") {
                    if host.campaign == nil { Button("Start Hosting") { host.start(campaign) } }
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(player.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #else
        .frame(minWidth: 440, minHeight: 520)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem {
                Menu("More", systemImage: "ellipsis.circle") {
                    SendNotesButton(campaign: campaign, player: player)
                    Button("Reset Link…", systemImage: "arrow.triangle.2.circlepath", role: .destructive) {
                        isConfirmingReset = true
                    }
                }
            }
        }
        .alert("Reset \(player.name)'s link?", isPresented: $isConfirmingReset) {
            Button("Reset Link", role: .destructive, action: resetLink)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The old link stops working at once, and \(player.name) scans a new code.")
        }
    }

    /// Kept out of undo, which could bring an old link back to life.
    private func resetLink() {
        modelContext.performWithoutUndo {
            player.resetLink()
            try? modelContext.save()
        }
        host.refresh()
    }
}

/// Sends a player's notes as a file, for anyone absent or whose browser
/// won't save from the page.
struct SendNotesButton: View {
    let campaign: Campaign
    let player: Player

    var body: some View {
        ShareLink("Send Notes…", item: NotesFile(campaign: campaign, player: player),
                  preview: SharePreview("Notes for \(player.name)"))
    }
}
