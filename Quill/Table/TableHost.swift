import Foundation
import Network
import SwiftData
import SwiftUI

/// Hosts one campaign for the players at the table. Lives as long as the
/// app, so moving between screens never interrupts players.
@Observable
final class TableHost {
    private(set) var campaign: Campaign?
    private(set) var state = TableServer.State.stopped
    /// Players with the page open right now.
    private(set) var connectedPlayerIDs: Set<UUID> = []
    private(set) var addresses: [LocalAddress] = []
    /// Set when the GM picks a network, on a device that has several.
    private var chosenAddress: LocalAddress?

    /// The address in players' codes.
    var address: LocalAddress? {
        get { chosenAddress.flatMap { addresses.contains($0) ? $0 : nil } ?? addresses.first }
        set { chosenAddress = newValue }
    }

    @ObservationIgnored private lazy var server = makeServer()
    @ObservationIgnored private var background: [Task<Void, Never>] = []
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    #if os(macOS)
    @ObservationIgnored private var activity: NSObjectProtocol?
    #else
    @ObservationIgnored private var backgroundTime: UIBackgroundTaskIdentifier?
    #endif

    private let preferredPort: UInt16
    private static let keepAliveInterval = Duration.seconds(15)
    private static let gone = "event: gone\ndata:\n\n"

    init(preferredPort: UInt16 = 8737) {
        self.preferredPort = preferredPort
    }

    // MARK: Hosting

    func isHosting(_ campaign: Campaign) -> Bool { self.campaign?.id == campaign.id }

    func isConnected(_ player: Player) -> Bool { connectedPlayerIDs.contains(player.id) }

    func start(_ campaign: Campaign) {
        stop()
        self.campaign = campaign
        server.start(port: preferredPort)
        watchNetwork()
        watchChanges()
        keepAwake(true)
    }

    func stop() {
        background.forEach { $0.cancel() }
        background = []
        refreshTask?.cancel()
        refreshTask = nil
        pathMonitor?.cancel()
        pathMonitor = nil
        campaign = nil
        server.stop()
        keepAwake(false)
    }

    #if os(iOS)
    /// iPadOS allows a short time in the background, enough to look something
    /// up in another app. After that Quill hangs up, so pages show that the
    /// GM is away, and starts again when it returns to the screen.
    func appChanged(to phase: ScenePhase) {
        guard campaign != nil else { return }
        switch phase {
        case .background where backgroundTime == nil:
            backgroundTime = UIApplication.shared.beginBackgroundTask { [weak self] in
                MainActor.assumeIsolated {
                    self?.server.stop()
                    self?.endBackgroundTime()
                }
            }
        case .active:
            endBackgroundTime()
            if state == .stopped { server.start(port: preferredPort) }
        default:
            break
        }
    }

    private func endBackgroundTime() {
        backgroundTime.map(UIApplication.shared.endBackgroundTask)
        backgroundTime = nil
    }
    #endif

    /// The address a player opens, or nil while nobody can connect.
    func link(for player: Player) -> URL? {
        guard case .ready(let port) = state, let address, !player.linkToken.isEmpty else { return nil }
        return URL(string: "http://\(address.host):\(port)/\(player.linkToken)")
    }

    // MARK: Answering

    private func makeServer() -> TableServer {
        let server = TableServer { [weak self] request in
            self?.reply(to: request) ?? .response(HTTPResponse(status: 404))
        }
        server.onStateChange = { [weak self] in self?.state = $0 }
        server.onStreamsChange = { [weak self] in self?.refresh() }
        return server
    }

    func reply(to request: HTTPRequest) -> TableServer.Reply {
        guard request.method == "GET" else { return .response(HTTPResponse(status: 405)) }
        switch request.path {
        case ["player.css"]:
            return .response(HTTPResponse(contentType: "text/css; charset=utf-8", body: Data(PlayerPage.asset("player", "css").utf8)))
        case ["player.js"]:
            return .response(HTTPResponse(contentType: "text/javascript; charset=utf-8", body: Data(PlayerPage.asset("player", "js").utf8)))
        default:
            break
        }
        let page = Array(request.path.dropFirst())
        guard let token = request.path.first, let campaign = openCampaign, let player = player(for: token) else {
            // An open page must learn that its link has ended.
            return .response(page == ["events"]
                ? HTTPResponse(contentType: "text/event-stream", body: Data(Self.gone.utf8))
                : .html(PlayerPage.unknownLink, status: 404))
        }
        switch page {
        case []:
            return .response(.html(PlayerPage.live(PlayerNotes(campaign: campaign, player: player), path: "/\(token)")))
        case ["events"]:
            return .stream(token)
        case ["save"]:
            return .response(.download(PlayerPage.saved(campaign: campaign, player: player),
                                       name: PlayerPage.fileName(campaign: campaign.name, player: player.name)))
        case _ where page.count == 2 && page[0] == "image":
            guard let id = UUID(uuidString: page[1]),
                  let picture = PlayerNotes.picture(handoutID: id, campaign: campaign, player: player) else { break }
            // The address changes with the picture, so keeping it is safe and
            // lets a page redraw while the GM's device is away.
            return .response(HTTPResponse(contentType: "image/jpeg",
                                          headers: ["Cache-Control": "private, max-age=86400"], body: picture))
        default:
            break
        }
        return .response(.html(PlayerPage.unknownLink, status: 404))
    }

    /// The hosted campaign, unless it has been deleted.
    private var openCampaign: Campaign? {
        campaign.flatMap { $0.isDeleted || $0.modelContext == nil ? nil : $0 }
    }

    private func player(for token: String) -> Player? {
        openCampaign?.orderedPlayers.first { !$0.linkToken.isEmpty && $0.linkToken == token }
    }

    // MARK: Live updates

    /// Sends each open page its player's notes if they have changed.
    func refresh(keepAlive: Bool = false) {
        guard campaign != nil else {
            connectedPlayerIDs = []
            return
        }
        guard let campaign = openCampaign else { return stop() }

        var connected: Set<UUID> = []
        for stream in server.streams {
            guard let player = player(for: stream.key) else {
                server.close(stream, with: Self.gone)
                continue
            }
            connected.insert(player.id)
            let content = PlayerPage.content(PlayerNotes(campaign: campaign, player: player), path: "/\(stream.key)")
            // JSON keeps the page on one line, which event streams need.
            guard let json = try? JSONEncoder().encode(content) else { continue }
            let sent = server.send("data: \(String(decoding: json, as: UTF8.self))\n\n", to: stream)
            if keepAlive && !sent { server.keepAlive(stream) }
        }
        if connected != connectedPlayerIDs { connectedPlayerIDs = connected }
    }

    private func watchChanges() {
        background = [
            Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: ModelContext.didSave) {
                    self?.refreshSoon()
                }
            },
            // Also picks up anything that arrived another way, such as iCloud.
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: Self.keepAliveInterval)
                    guard !Task.isCancelled else { return }
                    self?.refresh(keepAlive: true)
                }
            },
        ]
    }

    /// One tap can save several times, so wait a moment and send once.
    private func refreshSoon() {
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
            self?.refreshTask = nil
            self?.refresh()
        }
    }

    // MARK: Device

    private func watchNetwork() {
        updateAddresses(preferred: [])
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let interfaces = path.availableInterfaces.map(\.name)
            MainActor.assumeIsolated { self?.updateAddresses(preferred: interfaces) }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }

    private func updateAddresses(preferred: [String]) {
        addresses = LocalAddress.current(preferred: preferred)
    }

    private func keepAwake(_ isOn: Bool) {
        #if os(macOS)
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = isOn ? ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .idleSystemSleepDisabled], reason: "Sharing notes with players") : nil
        #else
        UIApplication.shared.isIdleTimerDisabled = isOn
        #endif
    }
}
