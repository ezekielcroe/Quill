import SwiftUI
import SwiftData

/// Where a GM starts a session and lets each player in.
struct HostSessionView: View {
    let campaign: Campaign

    @Environment(TableHost.self) private var host
    @Environment(Router.self) private var router
    @State private var shownPlayer: Player?

    var body: some View {
        Form {
            if host.isHosting(campaign) {
                hostingSection
                playersSection
            } else {
                startSection
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Session")
        .sheet(item: $shownPlayer) { player in
            NavigationStack { PlayerCodeView(campaign: campaign, player: player) }
        }
    }

    // MARK: Before hosting

    private var startSection: some View {
        Section {
            if campaign.activePlayers.isEmpty {
                Button("Add Players", systemImage: "person.badge.plus") { router.root = .players }
            } else {
                Button("Start Hosting", systemImage: "antenna.radiowaves.left.and.right") { host.start(campaign) }
            }
            if let other = host.campaign {
                Text("You're hosting “\(other.name)”. Starting here ends that session.")
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text(campaign.activePlayers.isEmpty
                 ? "Each person at your table needs a place in the roster before they can join."
                 : "Players join by scanning a code with their phone. They need to be on the same Wi-Fi as this device.")
        }
    }

    // MARK: While hosting

    private var hostingSection: some View {
        Section {
            switch host.state {
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                Button("Try Again", systemImage: "arrow.clockwise") { host.start(campaign) }
            case .ready where host.addresses.isEmpty:
                Label("This device isn't on a network. Join Wi-Fi or turn on Personal Hotspot, and the codes will appear.",
                      systemImage: "wifi.slash")
            case .ready:
                Label("Hosting “\(campaign.name)”", systemImage: "antenna.radiowaves.left.and.right")
                if host.addresses.count > 1 { addressPicker }
            case .starting, .stopped:
                Label("Starting…", systemImage: "antenna.radiowaves.left.and.right")
            }
            Button("Stop Hosting", systemImage: "stop.circle", role: .destructive) { host.stop() }
        } footer: {
            #if os(iOS)
            Text("Keep Quill on screen while you play. If you switch apps for long, players keep what they have and catch up when you come back.")
            #else
            Text("Your Mac stays awake while you host. Players catch up by themselves if they lose the connection.")
            #endif
        }
    }

    private var addressPicker: some View {
        @Bindable var host = host
        return Picker("Network", selection: $host.address) {
            ForEach(host.addresses) { Text($0.name).tag(Optional($0)) }
        }
    }

    private var playersSection: some View {
        Section("Players") {
            ForEach(campaign.activePlayers) { player in
                let isConnected = host.connectedPlayerIDs.contains(player.id)
                Button {
                    shownPlayer = player
                } label: {
                    HStack {
                        Label(player.name, systemImage: "qrcode")
                        Spacer()
                        Text(isConnected ? "Connected" : "Not connected")
                            .foregroundStyle(isConnected ? .primary : .secondary)
                    }
                }
                .buttonStyle(.row)
            }
            if campaign.activePlayers.isEmpty {
                Button("Add Players", systemImage: "person.badge.plus") { router.root = .players }
            }
        }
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
