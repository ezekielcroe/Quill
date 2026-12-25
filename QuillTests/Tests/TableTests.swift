import CoreImage
import Foundation
import Network
import SwiftData
import Testing
@testable import Quill

/// Players at the table: who gets which page, and what is on it. The tests
/// use the actual server over a local connection.
@MainActor
@Suite("Table", .serialized)
struct TableTests {
    let context: ModelContext
    let campaign: Campaign
    let ana: Player
    let ben: Player
    let thread: StoryThread
    let track: Track
    let letter: Handout

    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale")
        context.insert(campaign)
        ana = Player(name: "Ana")
        ben = Player(name: "Ben")
        for player in [ana, ben] { context.insert(player); player.campaign = campaign }

        thread = StoryThread(name: "Harbour plot", text: "Captain Vex works for the smugglers")
        track = Track(name: "Alarm", limit: 6)
        letter = Handout(name: "Torn letter", text: "Meet at dusk")
        for item in [thread, track, letter] as [any PersistentModel] { context.insert(item) }
        thread.campaign = campaign
        track.campaign = campaign
        track.thread = thread
        letter.campaign = campaign
        letter.owner = .thread(thread)
        letter.setImage(Self.jpeg())
        try context.save()
    }

    private func share(_ item: any Shareable, with players: Player...) {
        ShareService.setAudience(players.isEmpty ? .gmOnly : .only(Set(players.map(\.id))),
                                 for: item, in: campaign, context: context)
    }

    private func page(for player: Player) -> String {
        PlayerPage.live(PlayerNotes(campaign: campaign, player: player), path: "/\(player.linkToken)")
    }

    private static func jpeg() -> Data {
        let image = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 40, height: 20))
        return CIContext().jpegRepresentation(of: image, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    }

    // MARK: Saved files

    @Test func longNamesStillMakeAFileThatCanBeSaved() throws {
        let name = PlayerPage.fileName(campaign: String(repeating: "The Drowned Valley ", count: 20),
                                       player: String(repeating: "🐉", count: 80))
        let url = FileManager.default.temporaryDirectory.appending(path: name)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: Never.self) { try Data("notes".utf8).write(to: url) }
        #expect(name.hasPrefix("The Drowned Valley") && name.contains("🐉") && name.hasSuffix(".html"))
    }

    // MARK: Contents

    @Test func pageHoldsOnlyWhatWasShared() {
        share(letter, with: ana)
        #expect(page(for: ana).contains("Torn letter"))
        #expect(!page(for: ben).contains("Torn letter"))
        #expect(page(for: ben).contains("Nothing shared yet"))
    }

    @Test func aHiddenThreadLeavesNoTrace() {
        share(letter, with: ana)
        share(track, with: ana)
        let page = page(for: ana)
        #expect(page.contains("Torn letter"))
        #expect(page.contains("0 of 6"))
        for trace in ["Harbour plot", "Vex", thread.id.uuidString] {
            #expect(!page.contains(trace), "\(trace) gave something away")
        }
    }

    @Test func linksOpenEntriesThePlayerKnows() {
        share(letter, with: ana)
        share(thread, with: ana)
        let page = page(for: ana)
        #expect(page.contains("<a href=\"#t-\(thread.id.uuidString)\">Harbour plot</a>"))
        #expect(page.contains("<a href=\"#t-\(letter.id.uuidString)\">Torn letter</a>"))
        #expect(!page.contains("Alarm"))
    }

    @Test func tracksSitUnderTheirThread() {
        let loose = Track(name: "Storm", shape: .number)
        context.insert(loose)
        loose.campaign = campaign
        for item in [loose, track, thread] as [any Shareable] { share(item, with: ana) }
        let group = PlayerNotes(campaign: campaign, player: ana).groups.first { $0.title == "Threads and tracks" }
        #expect(group?.entries.map(\.title) == ["Harbour plot", "Alarm", "Storm"])
    }

    @Test func progressShowsWithoutTheGMsReason() {
        share(track, with: ana)
        track.move(by: 1)
        let step = track.move(by: 1)
        step?.reason = "Ben talked to the Watch"
        #expect(page(for: ana).contains("2 of 6"))
        #expect(!page(for: ana).contains("talked to the Watch"))
        step?.isReasonShared = true
        #expect(page(for: ana).contains("Ben talked to the Watch"))
        #expect(!page(for: ben).contains("Watch"))
    }

    @Test func newestShareIsOnTop() async throws {
        share(letter, with: ana)
        try await Task.sleep(for: .milliseconds(5))
        share(thread, with: ana)
        #expect(PlayerNotes(campaign: campaign, player: ana).latest?.title == "Harbour plot")
    }

    @Test func textCannotBecomeCode() {
        let attack = "<script>alert('x')</script>\"&"
        letter.name = attack
        letter.text = attack
        campaign.name = attack
        ana.name = attack
        share(letter, with: ana)
        let saved = PlayerPage.saved(campaign: campaign, player: ana)
        #expect(!page(for: ana).contains("<script>alert"))
        #expect(!saved.contains("<script"))
        #expect(saved.contains("&lt;script&gt;alert(&#39;x&#39;)&lt;/script&gt;&quot;&amp;"))
    }

    // MARK: Saved file

    @Test func savedFileStandsAlone() {
        share(letter, with: ana)
        let file = PlayerPage.saved(campaign: campaign, player: ana)
        #expect(file.contains("data:image/jpeg;base64,"))
        #expect(file.contains(":root"))
        #expect(!file.contains(ana.linkToken))
        for outside in ["http://", "https://", "src=\"/", "href=\"/", "<script"] {
            #expect(!file.contains(outside), "The file needs \(outside)")
        }
        #expect(!PlayerPage.saved(campaign: campaign, player: ben).contains("Torn letter"))
    }

    @Test func fileNamesAreSafe() {
        let name = PlayerPage.fileName(campaign: "Ash/Bone: \"One\"", player: "Zoë\n", on: Date(timeIntervalSince1970: 0))
        #expect(name.hasSuffix(".html"))
        #expect(!name.contains { "/:\"\n".contains($0) })
        #expect(name.contains("Zoë"))
    }

    // MARK: Requests

    @Test func requestsAreReadCarefully() {
        func parse(_ text: String) -> HTTPRequest.ParseResult { HTTPRequest.parse(Data(text.utf8)) }
        #expect(parse("GET /a/b?v=1 HTTP/1.1\r\nHost: x\r\n\r\n") == .request(HTTPRequest(method: "GET", path: ["a", "b"])))
        #expect(parse("GET / HTTP/1.1\r\n\r\n") == .request(HTTPRequest(method: "GET", path: [])))
        #expect(parse("GET /a HTTP/1.1\r\nHos") == .incomplete)
        #expect(parse("hello\r\n\r\n") == .malformed)
        #expect(parse(String(repeating: "a", count: HTTPRequest.maxSize)) == .malformed)
    }

    @Test func linksAreLongAndDifferent() {
        #expect(ana.linkToken.count == 32)
        #expect(ana.linkToken != ben.linkToken)
    }

    @Test func codesPreferTheNetworkPlayersShare() {
        let machine = LocalAddress(interface: "bridge100", host: "10.211.55.2")
        let cable = LocalAddress(interface: "en5", host: "192.168.1.9")
        let wifi = LocalAddress(interface: "en0", host: "192.168.8.120")
        #expect(LocalAddress.ranked([machine, cable, wifi], preferred: []).first == wifi)
        #expect(LocalAddress.ranked([machine, cable, wifi], preferred: ["en5", "en0"]) == [cable, wifi, machine])
    }

    @Test func codeCarriesTheLink() throws {
        let link = "http://192.168.100.200:8737/\(ana.linkToken)"
        let code = CIImage(cgImage: try #require(QRCode.image(for: link)))
            .transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil)
        #expect((detector?.features(in: code).first as? CIQRCodeFeature)?.messageString == link)
    }

    // MARK: Over a connection

    @Test func playersGetTheirOwnPages() async throws {
        let table = try await RunningTable(campaign)
        defer { table.host.stop() }
        share(letter, with: ana)

        let own = try await table.get("/\(ana.linkToken)")
        #expect(own.status == 200)
        #expect(own.text.contains("Torn letter"))
        #expect(!own.text.contains(ben.linkToken))
        #expect(try await !table.get("/\(ben.linkToken)").text.contains("Torn letter"))
        #expect(try await table.get("/player.css").text.contains("--accent"))
        #expect(try await table.get("/player.js").text.contains("EventSource"))
        #expect(try await table.get("/\(ana.linkToken)/save").head.contains("attachment"))
    }

    @Test func otherLinksAreRefused() async throws {
        let table = try await RunningTable(campaign)
        defer { table.host.stop() }
        share(letter, with: ana)
        let old = ana.linkToken
        ana.resetLink()

        for path in ["/", "/guess", "/\(old)", "/\(old)/save", "/\(ben.linkToken)/image/\(letter.id.uuidString)"] {
            let answer = try await table.get(path)
            #expect(answer.status == 404, "\(path) was answered")
            #expect(!answer.text.contains("Torn letter"))
        }
        #expect(try await table.get("/\(old)/events").text.contains("event: gone"))
        #expect(try await table.get("/\(ana.linkToken)").status == 200)
        #expect(try await table.get("/\(ana.linkToken)/image/\(letter.id.uuidString)").status == 200)

        let removed = ben.linkToken
        ben.modelContext?.delete(ben)
        try campaign.modelContext?.save()
        #expect(try await table.get("/\(removed)").status == 404)
    }

    @Test func openPagesFollowChanges() async throws {
        let table = try await RunningTable(campaign)
        defer { table.host.stop() }
        let anaPage = try await table.open("/\(ana.linkToken)/events")
        let benPage = try await table.open("/\(ben.linkToken)/events")
        try await wait { table.host.connectedPlayerIDs.count == 2 }

        share(letter, with: ana)
        try await wait { anaPage.last.contains("Torn letter") }
        #expect(!benPage.received.contains("Torn letter"))

        share(letter)
        try await wait { !anaPage.last.contains("Torn letter") }

        ana.resetLink()
        table.host.refresh()
        try await wait { anaPage.received.contains("event: gone") }
        try await wait { table.host.connectedPlayerIDs == [ben.id] }
    }

    @Test func pagesSurviveARestart() async throws {
        let table = try await RunningTable(campaign)
        defer { table.host.stop() }
        let port = table.port
        table.host.stop()
        #expect(table.host.connectedPlayerIDs.isEmpty)
        let again = try await RunningTable(campaign, port: port)
        defer { again.host.stop() }
        #expect(again.port == port)
        #expect(try await again.get("/\(ana.linkToken)").status == 200)
    }

    /// Starting again at once finds the old connection still closing. A
    /// different port would make every player's code useless.
    @Test func thePortStaysTheSameHoweverQuicklyHostingRestarts() async throws {
        let first = try await RunningTable(campaign)
        first.host.stop()
        let table = try await RunningTable(campaign, port: first.port)
        defer { table.host.stop() }
        for restart in 1...10 {
            let page = try await table.open("/\(ana.linkToken)/events")
            try await wait { page.last.contains("data:") }
            table.host.start(campaign)
            try await wait { table.host.state != .starting }
            try #require(table.host.state == .ready(port: first.port), "Moved at restart \(restart)")
        }
    }

    @Test func hostingMovesOnlyIfThePortStaysTaken() async throws {
        let first = try await RunningTable(campaign)
        defer { first.host.stop() }
        let second = try await RunningTable(campaign, port: first.port)
        defer { second.host.stop() }
        #expect(second.port != first.port)
        #expect(try await second.get("/\(ana.linkToken)").status == 200)
    }

    private func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<300 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition(), "Nothing arrived within 3 seconds")
    }
}

// MARK: - Helpers

/// A host on this device, with just enough of a browser to talk to it.
@MainActor
private final class RunningTable {
    let host: TableHost
    let port: UInt16

    init(_ campaign: Campaign, port: UInt16 = 0) async throws {
        host = TableHost(preferredPort: port)
        host.start(campaign)
        for _ in 0..<300 {
            if case .ready = host.state { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready(let port) = host.state else { throw URLError(.cannotConnectToHost) }
        self.port = port
    }

    struct Answer {
        let status: Int
        let head: String
        let text: String
    }

    func get(_ path: String) async throws -> Answer {
        let page = try await open(path)
        for _ in 0..<300 where !page.isClosed { try await Task.sleep(for: .milliseconds(10)) }
        guard page.isClosed, let split = page.received.range(of: "\r\n\r\n") else { throw URLError(.badServerResponse) }
        let head = String(page.received[..<split.lowerBound])
        return Answer(status: Int(head.split(separator: " ")[1]) ?? 0, head: head,
                      text: String(page.received[split.upperBound...]))
    }

    func open(_ path: String) async throws -> OpenPage {
        let page = OpenPage(port: port)
        page.ask("GET \(path) HTTP/1.1\r\nHost: table\r\n\r\n")
        return page
    }
}

@MainActor
private final class OpenPage {
    private let connection: NWConnection
    private var data = Data()
    private(set) var isClosed = false

    var received: String { String(decoding: data, as: UTF8.self) }
    /// The most recent update on a live page.
    var last: String { received.components(separatedBy: "\n\n").last { $0.contains("data:") } ?? "" }

    init(port: UInt16) {
        connection = NWConnection(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!, using: .tcp)
        connection.start(queue: .main)
        read()
    }

    func ask(_ request: String) {
        connection.send(content: Data(request.utf8), completion: .contentProcessed { _ in })
    }

    private func read() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.data += data ?? Data()
                if isComplete || error != nil { self.isClosed = true } else { self.read() }
            }
        }
    }
}
