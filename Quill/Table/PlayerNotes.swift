import Foundation

/// Everything one player may read, as plain values.
///
/// This is the only place that decides what reaches a player. The page, the
/// saved file and the live updates are all built from it, so hidden items
/// leave no trace in any of them. Tags and bank notes never get this far.
struct PlayerNotes {
    let campaignName: String
    let playerName: String
    /// The campaign's current date, when the GM shares it.
    let date: String?
    /// Today's phase of each moon, which goes along with the date.
    let moons: [String]
    /// This player's own stats, where the GM shows them.
    let stats: [Stat]
    let groups: [Group]

    /// The entry shared with this player most recently.
    var latest: Entry? {
        groups.flatMap(\.entries).max { $0.sharedAt < $1.sharedAt }
    }

    struct Stat {
        let name: String
        let value: String
    }

    struct Group {
        let title: String
        let entries: [Entry]
    }

    struct Entry {
        let id: UUID
        let kind: String
        let title: String
        let text: String
        var detail: String?
        let sharedAt: Date
        var picture: Picture?
        var progress: Progress?
        var links: [LinkList] = []
    }

    /// Where a track stands.
    struct Progress {
        /// "3 of 8", "5" or "d6 d8".
        let summary: String
        /// Set when there are segments to draw.
        var segments: (filled: Int, total: Int)?
        /// What moved it, where the GM has shown that. Newest first.
        let reasons: [Reason]
    }

    struct Reason {
        let text: String
        let date: Date
    }

    /// Other entries this player can open.
    struct LinkList {
        let title: String
        let links: [Link]
    }

    struct Link {
        let id: UUID
        let name: String
    }

    struct Picture {
        let handoutID: UUID
        let width: Int
        let height: Int
        /// Changes with the picture, so browsers don't show an old copy.
        let version: Int
    }
}

// MARK: - Building

extension PlayerNotes {
    init(campaign: Campaign, player: Player) {
        self = Builder(campaign: campaign, player: player).notes()
    }

    /// The picture on a handout, if this player may see it.
    static func picture(handoutID: UUID, campaign: Campaign, player: Player) -> Data? {
        campaign.allHandouts
            .first { $0.id == handoutID && $0.isVisible(to: player) }?
            .imageData
    }
}

private extension Shareable {
    func isVisible(to player: Player) -> Bool {
        !isArchived && audience.includes(player: player.id)
    }
}

private struct Builder {
    let campaign: Campaign
    let player: Player
    let events: [CalendarEvent]
    let threads: [StoryThread]
    let tracks: [Track]
    let handouts: [Handout]
    /// The name of each entry the player can open, by ID.
    let names: [UUID: String]
    /// When each item was last shared with this player.
    let sharedDates: [UUID: Date]

    init(campaign: Campaign, player: Player) {
        self.campaign = campaign
        self.player = player
        events = campaign.allEvents.filter { $0.isVisible(to: player) }.inOrder
        threads = campaign.allThreads.filter { $0.isVisible(to: player) }.inOrder
        tracks = campaign.allTracks.filter { $0.isVisible(to: player) }.inOrder
        handouts = campaign.allHandouts.filter { $0.isVisible(to: player) }

        let items: [any Shareable] = events + threads + tracks + handouts
        names = Dictionary(items.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })

        var dates: [UUID: Date] = [:]
        for record in campaign.shareRecords ?? []
        where !record.isTakenBack && record.audience.includes(player: player.id) {
            dates[record.itemID] = max(record.date, dates[record.itemID] ?? .distantPast)
        }
        sharedDates = dates
    }

    func notes() -> PlayerNotes {
        // The GM shows or hides today as a whole.
        let today = campaign.calendarSystem.flatMap { $0.isDateShared ? $0 : nil }
        let groups: [PlayerNotes.Group] = [
            .init(title: "Events", entries: events.map(entry)),
            .init(title: "Threads and tracks", entries: threadsAndTracks),
            .init(title: "Handouts", entries: handouts.map(entry).sorted { $0.sharedAt > $1.sharedAt }),
        ]
        return PlayerNotes(
            campaignName: campaign.name,
            playerName: player.name,
            date: today.map { $0.displayString(forEpochDay: $0.currentEpochDay) },
            moons: today.map { $0.moons.sightings(on: $0.currentEpochDay).map(\.name) } ?? [],
            stats: campaign.orderedStats.filter(\.isShared).compactMap { stat in
                let line = player.line(for: stat)
                return line.isTracked ? .init(name: stat.name, value: line.text) : nil
            },
            groups: groups.filter { !$0.entries.isEmpty }
        )
    }

    // MARK: Entries

    /// Each thread with its tracks below it, then the tracks left over. A
    /// track of a hidden thread is one of those, so nothing hints at it.
    private var threadsAndTracks: [PlayerNotes.Entry] {
        let shownThreads = Set(threads.map(\.id))
        let owned = Dictionary(grouping: tracks) { track in
            track.thread.flatMap { shownThreads.contains($0.id) ? $0.id : nil }
        }
        return threads.flatMap { thread in [entry(thread)] + (owned[thread.id] ?? []).map(entry) }
            + (owned[nil] ?? []).map(entry)
    }

    private func entry(_ event: CalendarEvent) -> PlayerNotes.Entry {
        .init(id: event.id, kind: "Event", title: event.name, text: event.text,
              detail: campaign.calendarSystem?.displayString(for: event), sharedAt: sharedAt(event.id),
              links: lists(("Threads", event.threads?.map(\.id)), ("Handouts", event.handouts?.map(\.id))))
    }

    private func entry(_ thread: StoryThread) -> PlayerNotes.Entry {
        .init(id: thread.id, kind: "Thread", title: thread.name, text: thread.text,
              detail: thread.isResolved ? "Resolved" : nil, sharedAt: sharedAt(thread.id),
              links: lists(("Tracks", thread.tracks?.map(\.id)), ("Events", thread.events?.map(\.id)),
                           ("Handouts", thread.handouts?.map(\.id))))
    }

    private func entry(_ track: Track) -> PlayerNotes.Entry {
        let reasons = track.orderedSteps.reversed().filter { $0.isReasonShared && !$0.reason.isEmpty }
        return .init(id: track.id, kind: "Track", title: track.name, text: track.text, sharedAt: sharedAt(track.id),
                     progress: .init(summary: track.summary,
                                     segments: track.shape == .segments ? track.limit.map { (track.amount, $0) } : nil,
                                     reasons: reasons.map { .init(text: $0.reason, date: $0.createdAt) }),
                     links: lists(("Part of", [track.thread?.id])))
    }

    private func entry(_ handout: Handout) -> PlayerNotes.Entry {
        .init(id: handout.id, kind: "Handout", title: handout.name, text: handout.text,
              sharedAt: sharedAt(handout.id), picture: picture(of: handout),
              links: lists(("Belongs to", [handout.owner?.id])))
    }

    // MARK: Pieces

    /// Items without a history line became visible when the player joined.
    private func sharedAt(_ id: UUID) -> Date { sharedDates[id] ?? player.createdAt }

    /// Links to anything the player can't open are left out.
    private func lists(_ lists: (title: String, ids: [UUID?]?)...) -> [PlayerNotes.LinkList] {
        lists.compactMap { title, ids in
            let links = (ids ?? []).compactMap { $0 }
                .compactMap { id in names[id].map { PlayerNotes.Link(id: id, name: $0) } }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return links.isEmpty ? nil : .init(title: title, links: links)
        }
    }

    private func picture(of handout: Handout) -> PlayerNotes.Picture? {
        guard handout.hasImage else { return nil }
        return .init(handoutID: handout.id, width: handout.imageWidth, height: handout.imageHeight,
                     version: Int(handout.modifiedAt.timeIntervalSince1970))
    }
}
