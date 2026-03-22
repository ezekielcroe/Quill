import SwiftUI
import SwiftData
import MultipeerConnectivity

// MARK: - Host View (GM Side)

struct P2PHostView: View {
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var sessionManager = P2PSessionManager()
    @State private var showingRevealSheet = false

    var body: some View {
        VStack(spacing: 20) {
            HintBanner.sharing
            
            // Session status
            sessionStatusSection

            // Connected peers
            peersSection

            // Controls
            controlsSection

            Spacer()
        }
        .padding()
        .navigationTitle("Share Session")
        .onDisappear {
            sessionManager.stopSession()
        }
    }

    @ViewBuilder
    private var sessionStatusSection: some View {
        VStack(spacing: 8) {
            Image(systemName: statusIcon)
                .font(.system(size: 40))
                .foregroundStyle(statusColor)
                .symbolEffect(.pulse, isActive: isSessionActive)

            Text(statusText)
                .font(.headline)

            Text(sessionIDText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospaced()

            if let lastPush = sessionManager.lastPushDate {
                Text("Last push: \(lastPush.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if let error = sessionManager.lastError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var peersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Connected Players")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(sessionManager.connectedPeers.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if sessionManager.connectedPeers.isEmpty {
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "person.slash")
                            .foregroundStyle(.secondary)
                        Text("Waiting for players...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 12)
            } else {
                ForEach(sessionManager.connectedPeers, id: \.displayName) { peer in
                    HStack(spacing: 10) {
                        Image(systemName: "person.circle.fill")
                            .foregroundStyle(.green)
                        Text(peer.displayName)
                            .font(.body)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.caption)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding()
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var controlsSection: some View {
        VStack(spacing: 12) {
            if isSessionActive {
                Button {
                    sessionManager.pushToPlayers()
                } label: {
                    Label("Push Update", systemImage: "arrow.up.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .disabled(sessionManager.connectedPeers.isEmpty)

                Button {
                    showingRevealSheet = true
                } label: {
                    Label("Reveal...", systemImage: "eye.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                .disabled(sessionManager.connectedPeers.isEmpty)

                Button(role: .destructive) {
                    sessionManager.stopSession()
                } label: {
                    Label("End Session", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    sessionManager.startHosting(campaign: campaign, modelContext: modelContext)
                } label: {
                    Label("Start Sharing", systemImage: "antenna.radiowaves.left.and.right")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .sheet(isPresented: $showingRevealSheet) {
            RevealSheet(campaign: campaign, sessionManager: sessionManager)
        }
    }

    private var isSessionActive: Bool {
        switch sessionManager.state {
        case .advertising, .connected: true
        default: false
        }
    }

    private var statusIcon: String {
        switch sessionManager.state {
        case .idle: "wifi.slash"
        case .advertising: "antenna.radiowaves.left.and.right"
        case .connected: "wifi"
        case .browsing: "magnifyingglass"
        case .error: "exclamationmark.triangle"
        }
    }

    private var statusColor: Color {
        switch sessionManager.state {
        case .idle: .secondary
        case .advertising: .orange
        case .connected: .green
        case .browsing: .blue
        case .error: .red
        }
    }

    private var statusText: String {
        switch sessionManager.state {
        case .idle: "Not Sharing"
        case .advertising: "Waiting for Players..."
        case .connected: "Live Session"
        case .browsing: "Browsing..."
        case .error: "Connection Error"
        }
    }

    private var sessionIDText: String {
        P2PSessionManager.sessionIdentifier(for: campaign)
    }
}

// MARK: - Reveal Sheet

struct RevealSheet: View {
    let campaign: Campaign
    @State var sessionManager: P2PSessionManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(campaign.allEntityInstances.filter { !$0.isRetired }.sorted(by: { $0.name < $1.name })) { entity in
                    Section(entity.name) {
                        if let entityType = entity.entityType {
                            let groups = entityType.resolvedTraitGroups(from: campaign)
                            ForEach(groups) { group in
                                let visibility = entity.effectiveVisibility(for: group)
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(group.name)
                                            .font(.body)
                                        Text("\(group.allProperties.count) properties")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if visibility == .partyVisible {
                                        Label("Visible", systemImage: "eye.fill")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    } else {
                                        Button("Reveal") {
                                            sessionManager.revealTraitGroup(group.id, on: entity)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Reveal Traits")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 400)
        #endif
    }
}

// MARK: - Browse View (Player Side)

struct P2PBrowseView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var sessionManager = P2PSessionManager()
    @State private var receivedCampaign: Campaign?
    @State private var isReceiving = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Status
                VStack(spacing: 8) {
                    Image(systemName: browseStatusIcon)
                        .font(.system(size: 40))
                        .foregroundStyle(browseStatusColor)
                        .symbolEffect(.pulse, isActive: isBrowsing)

                    Text(browseStatusText)
                        .font(.headline)

                    if let error = sessionManager.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding()

                // Discovered sessions
                if !sessionManager.discoveredSessions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Available Sessions")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal)

                        ForEach(sessionManager.discoveredSessions) { session in
                            Button {
                                sessionManager.joinSession(session)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(session.campaignName)
                                            .font(.headline)
                                        Text("Hosted by \(session.hostName)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.right.circle.fill")
                                        .foregroundStyle(.accent)
                                }
                                .padding()
                                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .padding(.horizontal)
                        }
                    }
                }

                if isReceiving {
                    ProgressView("Receiving campaign data...")
                        .padding()
                }

                Spacer()

                // Controls
                if isBrowsing || isConnected {
                    Button(role: .destructive) {
                        sessionManager.stopSession()
                    } label: {
                        Label("Disconnect", systemImage: "xmark.circle")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal)
                } else {
                    Button {
                        startBrowsing()
                    } label: {
                        Label("Find Sessions", systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal)
                }
            }
            .padding(.vertical)
            .navigationTitle("Join Session")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        sessionManager.stopSession()
                        dismiss()
                    }
                }
            }
            .onAppear { startBrowsing() }
            .onDisappear { sessionManager.stopSession() }
        }
    }

    private func startBrowsing() {
        sessionManager.onDataReceived = { data in
            handleReceivedData(data)
        }
        sessionManager.startBrowsing()
    }

    private func handleReceivedData(_ data: Data) {
        isReceiving = true
        do {
            let payload = try P2PSerializer.deserialize(data: data)
            let hostName = sessionManager.connectedPeers.first?.displayName ?? "Unknown"
            let campaign = try P2PReceiverService.applyPayload(
                payload,
                hostName: hostName,
                modelContext: modelContext
            )
            receivedCampaign = campaign
            isReceiving = false
        } catch {
            sessionManager.setError("Failed to process data: \(error.localizedDescription)")
            isReceiving = false
        }
    }

    private var isBrowsing: Bool {
        if case .browsing = sessionManager.state { return true }
        return false
    }

    private var isConnected: Bool {
        if case .connected = sessionManager.state { return true }
        return false
    }

    private var browseStatusIcon: String {
        switch sessionManager.state {
        case .idle: "wifi.slash"
        case .browsing: "magnifyingglass"
        case .connected: "wifi"
        default: "exclamationmark.triangle"
        }
    }

    private var browseStatusColor: Color {
        switch sessionManager.state {
        case .idle: .secondary
        case .browsing: .blue
        case .connected: .green
        default: .red
        }
    }

    private var browseStatusText: String {
        switch sessionManager.state {
        case .idle: "Not Connected"
        case .browsing: "Looking for Sessions..."
        case .connected: "Connected"
        default: "Error"
        }
    }
}

// MARK: - Received Campaign Banner

/// Shows staleness info on a received campaign.
struct ReceivedCampaignBanner: View {
    let campaign: Campaign

    var body: some View {
        if campaign.source == .received {
            HStack(spacing: 8) {
                Image(systemName: "eye")
                    .font(.caption)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read-only — shared by \(campaign.sourceHostName ?? "Unknown")")
                        .font(.caption.weight(.medium))
                    Text("Last updated: \(campaign.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption2)
                }
                Spacer()
            }
            .padding(10)
            .foregroundStyle(.secondary)
            .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal)
        }
    }
}
