import Foundation
import SwiftData

/// One group's game, and everything the GM keeps for it. The table follows
/// its calendar, events, threads, tracks and handouts. Notes stay with the GM.
@Model
final class Campaign {
    var id: UUID = UUID()
    var name: String = ""
    var campaignDescription: String = ""
    var createdAt: Date = Date()
    /// When the GM last opened it, which orders the list of campaigns.
    var openedAt: Date = Date()
    var statColumnsRaw: Int = StatColumns.maximum.rawValue

    @Relationship(deleteRule: .cascade, inverse: \Note.campaign)
    var notes: [Note]?
    @Relationship(deleteRule: .cascade, inverse: \Tag.campaign)
    var tags: [Tag]?

    @Relationship(deleteRule: .cascade, inverse: \CalendarSystem.campaign)
    var calendarSystem: CalendarSystem?
    @Relationship(deleteRule: .cascade, inverse: \CalendarEvent.campaign)
    var events: [CalendarEvent]?
    @Relationship(deleteRule: .cascade, inverse: \StoryThread.campaign)
    var threads: [StoryThread]?
    @Relationship(deleteRule: .cascade, inverse: \Track.campaign)
    var tracks: [Track]?
    @Relationship(deleteRule: .cascade, inverse: \Handout.campaign)
    var handouts: [Handout]?

    @Relationship(deleteRule: .cascade, inverse: \Player.campaign)
    var players: [Player]?
    @Relationship(deleteRule: .cascade, inverse: \Stat.campaign)
    var stats: [Stat]?
    @Relationship(deleteRule: .cascade, inverse: \ShareRecord.campaign)
    var shareRecords: [ShareRecord]?

    // iCloud needs every relationship to be optional, so these read an
    // absent one as empty.

    var allEvents: [CalendarEvent] { events ?? [] }
    var allThreads: [StoryThread] { threads ?? [] }
    var allTracks: [Track] { tracks ?? [] }
    var allHandouts: [Handout] { handouts ?? [] }

    /// In the order the GM added them.
    var orderedPlayers: [Player] { (players ?? []).sorted { $0.createdAt < $1.createdAt } }
    var roster: Set<UUID> { Set((players ?? []).map(\.id)) }

    var sortedTags: [Tag] {
        (tags ?? []).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Newest first.
    var shareHistory: [ShareRecord] { (shareRecords ?? []).sorted { $0.date > $1.date } }

    init(name: String, description: String = "") {
        self.id = UUID()
        self.name = name
        self.campaignDescription = description
        self.createdAt = Date()
        self.openedAt = Date()
    }
}
