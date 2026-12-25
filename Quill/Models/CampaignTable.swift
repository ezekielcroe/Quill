import Foundation

/// What the Table screen puts in front of the GM during a session.
extension Campaign {
    // MARK: Sharing

    /// Handouts nobody has yet. Those for something happening today come
    /// first, then whatever the GM worked on last.
    var readyToShare: [Handout] {
        let today = calendarSystem?.currentEpochDay
        func isForToday(_ handout: Handout) -> Bool { today.map { handout.event?.happens(on: $0) == true } ?? false }
        return allHandouts
            .filter { !$0.isArchived && $0.audience.reachesNobody(in: roster) }
            .sorted { isForToday($0) == isForToday($1) ? $0.modifiedAt > $1.modifiedAt : isForToday($0) }
    }

    struct SharedItem: Identifiable {
        let item: any Shareable
        /// When someone last gained it.
        let date: Date
        var id: UUID { item.id }
    }

    /// Everything players can see now, the latest first.
    var sharedNow: [SharedItem] {
        let dates = Dictionary((shareRecords ?? []).filter { !$0.isTakenBack }.map { ($0.itemID, $0.date) }, uniquingKeysWith: max)
        let items: [any Shareable] = allEvents + allThreads + allTracks + allHandouts
        return items
            .filter { !$0.isArchived && !$0.audience.reachesNobody(in: roster) }
            .map { SharedItem(item: $0, date: dates[$0.id] ?? $0.modifiedAt) }
            .sorted { $0.date > $1.date }
    }

    // MARK: In play

    var openThreads: [StoryThread] { allThreads.filter { !$0.isArchived && !$0.isResolved }.inOrder }

    /// Tracks that stand alone. Those of an open thread are listed with it,
    /// and those of a thread that is over are left out.
    var looseTracks: [Track] { allTracks.active.filter { $0.thread == nil } }

    // MARK: Players

    /// Stats are kept for players, so there is nothing to show without both.
    var hasStatsToShow: Bool { stats?.isEmpty == false && players?.isEmpty == false }

    // MARK: Dates

    /// The calendar, once it has months to put a date in.
    var usableCalendar: CalendarSystem? { calendarSystem.flatMap { $0.math.isValid ? $0 : nil } }

    func events(on day: Int) -> [CalendarEvent] {
        allEvents.filter { !$0.isArchived && $0.happens(on: day) }.inOrder
    }

    func nextEvent(after day: Int) -> CalendarEvent? {
        allEvents.filter { !$0.isArchived && ($0.startEpochDay ?? .min) > day }.inOrder.first
    }
}

extension Audience {
    /// True for GM only, and for something shared with players who have
    /// since left.
    func reachesNobody(in roster: Set<UUID>) -> Bool {
        switch kind {
        case .gmOnly: true
        case .party: false
        case .players: playerIDs.isDisjoint(with: roster)
        }
    }
}
