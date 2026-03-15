import Foundation
import MultipeerConnectivity
import SwiftData
import Combine

// MARK: - P2P Session Manager

/// Manages MultipeerConnectivity sessions for one-way push of campaign data.
/// The GM hosts; players browse and join. Sessions are identified by campaign name
/// with an appended short hash to avoid collisions.
@Observable
final class P2PSessionManager: NSObject {

    // MARK: - State

    enum Role { case host, player, idle }
    enum SessionState { case idle, advertising, browsing, connected, error(String) }

    private(set) var role: Role = .idle
    private(set) var state: SessionState = .idle
    private(set) var connectedPeers: [MCPeerID] = []
    private(set) var discoveredSessions: [DiscoveredSession] = []
    private(set) var lastPushDate: Date?
    private(set) var lastError: String?

    struct DiscoveredSession: Identifiable, Hashable {
        let id: String
        let peerID: MCPeerID
        let campaignName: String
        let hostName: String
    }

    // MARK: - MC Internals

    private var peerID: MCPeerID
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?

    /// Campaign being hosted (GM side).
    private var hostedCampaign: Campaign?
    private var modelContext: ModelContext?

    /// Callback for when a player receives campaign data.
    var onDataReceived: ((Data) -> Void)?

    private static let serviceType = "quill-p2p" // Max 15 chars, lowercase + hyphens

    // MARK: - Init

    override init() {
        #if os(macOS)
        self.peerID = MCPeerID(displayName: Host.current().localizedName ?? "Mac")
        #else
        self.peerID = MCPeerID(displayName: UIDevice.current.name)
        #endif
        super.init()
    }

    // MARK: - Host (GM) API

    /// Start hosting a P2P session for the given campaign.
    func startHosting(campaign: Campaign, modelContext: ModelContext) {
        stopSession()

        self.hostedCampaign = campaign
        self.modelContext = modelContext
        self.role = .host

        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let sessionID = Self.sessionIdentifier(for: campaign)
        let discoveryInfo: [String: String] = [
            "campaignName": campaign.name,
            "sessionID": sessionID,
        ]

        let advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: discoveryInfo,
            serviceType: Self.serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser

        state = .advertising
    }

    /// Push current campaign data to all connected peers.
    func pushToPlayers() {
        guard role == .host,
              let campaign = hostedCampaign,
              let session,
              !session.connectedPeers.isEmpty else { return }

        do {
            let payload = try P2PSerializer.serialize(campaign: campaign)
            try session.send(payload, toPeers: session.connectedPeers, with: .reliable)
            lastPushDate = Date()
        } catch {
            lastError = "Push failed: \(error.localizedDescription)"
            state = .error(error.localizedDescription)
        }
    }

    /// Reveal a specific trait group on a specific entity and push the update.
    func revealTraitGroup(_ traitGroupID: UUID, on entity: EntityInstance) {
        var overrides = entity.visibilityOverrides
        overrides[traitGroupID] = .partyVisible
        entity.visibilityOverrides = overrides
        entity.modifiedAt = Date()
        pushToPlayers()
    }

    // MARK: - Browse (Player) API

    /// Start browsing for available Quill P2P sessions.
    func startBrowsing() {
        stopSession()

        self.role = .player
        self.discoveredSessions = []

        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser

        state = .browsing
    }

    /// Join a discovered session.
    func joinSession(_ discovered: DiscoveredSession) {
        guard let session, let browser else { return }
        browser.invitePeer(discovered.peerID, to: session, withContext: nil, timeout: 30)
    }

    // MARK: - Shared

    func stopSession() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()

        advertiser = nil
        browser = nil
        session = nil
        hostedCampaign = nil
        modelContext = nil

        role = .idle
        state = .idle
        connectedPeers = []
        discoveredSessions = []
        lastError = nil
    }

    // MARK: - Helpers
    
    /// Set an error message (used by external receivers).
    func setError(_ message: String) {
        lastError = message
    }

    /// Generate a unique session identifier: campaign name + short hash of campaign ID.
    static func sessionIdentifier(for campaign: Campaign) -> String {
        let hash = String(campaign.id.uuidString.prefix(6))
        return "\(campaign.name)-\(hash)"
    }
}

// MARK: - MCSessionDelegate

extension P2PSessionManager: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in
            self.connectedPeers = session.connectedPeers
            switch state {
            case .connected:
                self.state = .connected
                // Auto-push on new player connection (host side)
                if role == .host {
                    pushToPlayers()
                }
            case .notConnected:
                if session.connectedPeers.isEmpty {
                    self.state = role == .host ? .advertising : .browsing
                }
            case .connecting:
                break
            @unknown default:
                break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in
            onDataReceived?(data)
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension P2PSessionManager: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // Auto-accept in MVP (single GM → multiple players)
        invitationHandler(true, session)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in
            lastError = "Advertising failed: \(error.localizedDescription)"
            state = .error(error.localizedDescription)
        }
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension P2PSessionManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            let campaignName = info?["campaignName"] ?? "Unknown"
            let sessionID = info?["sessionID"] ?? peerID.displayName
            let session = DiscoveredSession(
                id: sessionID,
                peerID: peerID,
                campaignName: campaignName,
                hostName: peerID.displayName
            )
            if !discoveredSessions.contains(where: { $0.id == session.id }) {
                discoveredSessions.append(session)
            }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in
            discoveredSessions.removeAll { $0.peerID == peerID }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in
            lastError = "Browsing failed: \(error.localizedDescription)"
            state = .error(error.localizedDescription)
        }
    }
}
