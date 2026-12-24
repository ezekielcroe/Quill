import Foundation
import MultipeerConnectivity
import SwiftData
import CryptoKit

// MARK: - Session Coordinator

/// The single P2P session manager for the app. Lives at app scope and is
/// injected via the SwiftUI environment — never created by a view — so a
/// session survives navigation on every platform. Replaces the two
/// independent P2PSessionManager instances whose onDisappear teardown
/// killed sessions mid-game.
///
/// Hosting pushes one payload per connected player, filtered to that
/// player's audience memberships (see PushSerializer). Unclaimed peers
/// receive nothing until the GM assigns them a roster slot.
@Observable
@MainActor
final class SessionCoordinator: NSObject {

    enum Role { case idle, host, player }
    enum SessionState: Equatable { case idle, advertising, browsing, connected, error(String) }

    // MARK: State

    private(set) var role: Role = .idle
    private(set) var state: SessionState = .idle
    private(set) var connectedPeers: [MCPeerID] = []
    private(set) var discoveredSessions: [DiscoveredSession] = []
    private(set) var lastPushDate: Date?
    private(set) var lastError: String?
    private(set) var lastReceiveResult: PushReceiver.Result?

    /// Peer → roster player assignments for the current hosted session.
    /// Persisted claims (Player.claimedPeerKey) auto-resolve reconnects;
    /// the GM assigns the rest from the session UI.
    private(set) var peerAssignments: [MCPeerID: UUID] = [:]

    struct DiscoveredSession: Identifiable, Hashable {
        let id: String
        let peerID: MCPeerID
        let campaignName: String
        let hostName: String
    }

    // MARK: Internals

    private let peerID: MCPeerID
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var hostedCampaign: Campaign?
    private var modelContext: ModelContext?

    private static let serviceType = "quill-p2p"

    override init() {
        #if os(macOS)
        self.peerID = MCPeerID(displayName: Host.current().localizedName ?? "Mac")
        #else
        self.peerID = MCPeerID(displayName: UIDevice.current.name)
        #endif
        super.init()
    }

    // MARK: - Host API

    func startHosting(campaign: Campaign, modelContext: ModelContext) {
        stopSession()
        hostedCampaign = campaign
        self.modelContext = modelContext
        role = .host

        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: [
                "campaignName": campaign.name,
                "sessionID": Self.sessionIdentifier(for: campaign),
            ],
            serviceType: Self.serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        state = .advertising
    }

    /// Assign a connected peer to a roster player and persist the claim.
    func assign(peer: MCPeerID, to player: Player) {
        peerAssignments[peer] = player.id
        player.claimedPeerKey = Self.peerKey(for: peer)
        pushTo(peer: peer)
    }

    func unassign(peer: MCPeerID) {
        peerAssignments[peer] = nil
    }

    /// Push to every assigned peer. Each recipient gets its own filtered
    /// payload; unassigned peers are skipped.
    func pushToAllPlayers() {
        guard role == .host, let campaign = hostedCampaign, let session else { return }
        var pushedAny = false
        for peer in session.connectedPeers {
            guard let playerID = peerAssignments[peer] else { continue }
            do {
                let payload = try PushSerializer.serialize(campaign: campaign, for: playerID)
                try session.send(payload, toPeers: [peer], with: .reliable)
                pushedAny = true
            } catch {
                lastError = "Push to \(peer.displayName) failed: \(error.localizedDescription)"
            }
        }
        if pushedAny { lastPushDate = Date() }
    }

    private func pushTo(peer: MCPeerID) {
        guard role == .host, let campaign = hostedCampaign, let session,
              let playerID = peerAssignments[peer] else { return }
        do {
            let payload = try PushSerializer.serialize(campaign: campaign, for: playerID)
            try session.send(payload, toPeers: [peer], with: .reliable)
            lastPushDate = Date()
        } catch {
            lastError = "Push to \(peer.displayName) failed: \(error.localizedDescription)"
        }
    }

    /// Reveal a trait group on an entity to the party and push.
    func revealTraitGroup(_ traitGroup: TraitGroup, on entity: EntityInstance, to audience: Audience = .party) {
        var overrides = entity.audienceOverrides
        overrides[traitGroup.id] = audience
        entity.audienceOverrides = overrides
        entity.touch()
        pushToAllPlayers()
    }

    // MARK: - Player API

    func startBrowsing(modelContext: ModelContext) {
        stopSession()
        self.modelContext = modelContext
        role = .player
        discoveredSessions = []

        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
        state = .browsing
    }

    func joinSession(_ discovered: DiscoveredSession) {
        guard let session, let browser else { return }
        browser.invitePeer(discovered.peerID, to: session, withContext: nil, timeout: 30)
    }

    /// Player side stays connected after joining so subsequent GM pushes
    /// land. Browsing stops once connected; the session itself persists
    /// until the player disconnects explicitly or the app terminates.
    func stopBrowsingKeepSession() {
        browser?.stopBrowsingForPeers()
        browser = nil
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
        peerAssignments = [:]
        role = .idle
        state = .idle
        connectedPeers = []
        discoveredSessions = []
        lastError = nil
    }

    var isHosting: Bool { role == .host }

    static func sessionIdentifier(for campaign: Campaign) -> String {
        "\(campaign.name)-\(campaign.id.uuidString.prefix(6))"
    }

    /// Stable key for reconnect resolution. Hash rather than raw display
    /// name so a stored roster doesn't carry other people's device names
    /// in the clear through CloudKit.
    static func peerKey(for peer: MCPeerID) -> String {
        let digest = SHA256.hash(data: Data(peer.displayName.utf8))
        return digest.map { String(format: "%02x", $0) }.joined().prefix(16).description
    }

    /// Auto-resolve a reconnecting peer against persisted roster claims.
    private func resolveClaim(for peer: MCPeerID) {
        guard let campaign = hostedCampaign else { return }
        let key = Self.peerKey(for: peer)
        if let player = campaign.allPlayers.first(where: { $0.claimedPeerKey == key && !$0.isArchived }) {
            peerAssignments[peer] = player.id
        }
    }
}

// MARK: - MCSessionDelegate

extension SessionCoordinator: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in
            self.connectedPeers = session.connectedPeers
            switch state {
            case .connected:
                self.state = .connected
                if self.role == .host {
                    self.resolveClaim(for: peerID)
                    if self.peerAssignments[peerID] != nil {
                        self.pushTo(peer: peerID)
                    }
                } else {
                    self.stopBrowsingKeepSession()
                }
            case .notConnected:
                self.peerAssignments[peerID] = nil
                if session.connectedPeers.isEmpty {
                    self.state = self.role == .host ? .advertising : .idle
                }
            case .connecting:
                break
            @unknown default:
                break
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in
            guard self.role == .player, let context = self.modelContext else { return }
            do {
                let push = try PayloadV2.decode(data)
                let result = try PushReceiver.apply(push, hostName: peerID.displayName, context: context)
                self.lastReceiveResult = result
                // Phase 2: request result.missingImageHashes from the host
                // via a small control message; host replies with
                // MCSession.sendResource per hash.
            } catch {
                self.lastError = error.localizedDescription
            }
        }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        // Phase 2: image resource landing — validate hash, ingest as ImageAsset.
    }
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension SessionCoordinator: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            invitationHandler(true, self.session)
        }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in
            self.lastError = "Advertising failed: \(error.localizedDescription)"
            self.state = .error(error.localizedDescription)
        }
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension SessionCoordinator: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in
            let found = DiscoveredSession(
                id: info?["sessionID"] ?? peerID.displayName,
                peerID: peerID,
                campaignName: info?["campaignName"] ?? "Unknown",
                hostName: peerID.displayName
            )
            if !self.discoveredSessions.contains(where: { $0.id == found.id }) {
                self.discoveredSessions.append(found)
            }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in
            self.discoveredSessions.removeAll { $0.peerID == peerID }
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in
            self.lastError = "Browsing failed: \(error.localizedDescription)"
            self.state = .error(error.localizedDescription)
        }
    }
}
