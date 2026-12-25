import Foundation
import SwiftData
import Testing
@testable import Quill

@MainActor
@Suite("Starter sets")
struct StarterSetTests {
    private let context: ModelContext

    init() throws { context = try TestStore.context() }

    private func starter(_ name: String) throws -> StarterSet {
        try #require(StarterSet.all.first { $0.name == name })
    }

    private func campaign(for starter: StarterSet) -> Campaign {
        let campaign = Campaign(name: starter.name)
        context.performUndoable("New Campaign") {
            context.insert(campaign)
            campaign.calendarSystem = (starter.calendar ?? CalendarPlan()).makeCalendar()
            starter.fill(campaign)
        }
        return campaign
    }

    /// A file with a mistake in it would leave its game out of the list.
    @Test func everyFileCanBeRead() {
        #expect(StarterSet.files.count == 5)
        #expect(StarterSet.all.map(\.name) == ["7th Sea", "Call of Cthulhu", "Cortex Prime", "D&D", "Daggerheart"])
    }

    @Test(arguments: StarterSet.all) func aNewCampaignGetsEverythingInTheSet(starter: StarterSet) throws {
        let campaign = campaign(for: starter)
        #expect(campaign.orderedStats.map(\.name) == starter.stats && !starter.stats.isEmpty)
        #expect(!campaign.sortedTags.isEmpty)
        #expect(Set(campaign.sortedTags.map(\.name)).count == campaign.sortedTags.count)
        #expect(campaign.calendarSystem?.math.isValid == true)
        #expect(starter.summary.contains(starter.stats[0]))
    }

    @Test(arguments: StarterSet.all) func nothingInASetReachesPlayers(starter: StarterSet) {
        let campaign = campaign(for: starter)
        let player = Player(name: "Ana")
        context.insert(player)
        player.campaign = campaign
        for stat in campaign.orderedStats { player.setLine(StatLine(entry: .number(7)), for: stat) }
        let notes = PlayerNotes(campaign: campaign, player: player)
        #expect(notes.stats.isEmpty && notes.date == nil && notes.moons.isEmpty && notes.groups.flatMap(\.entries).isEmpty)
    }

    @Test func tracksStartTheWayTheGameDoes() throws {
        func track(in name: String) throws -> Track? { campaign(for: try starter(name)).allTracks.first }
        #expect(try track(in: "Daggerheart")?.summary == "0 of 12")
        #expect(try track(in: "Cortex Prime")?.summary == "d6 d6")
        #expect(try track(in: "7th Sea")?.summary == "0")
        #expect(try track(in: "D&D") == nil)
    }

    @Test func callOfCthulhuStartsInTheTwenties() throws {
        let calendar = try #require(campaign(for: starter("Call of Cthulhu")).calendarSystem)
        #expect(calendar.displayString(forEpochDay: 0) == "Day 1 of January, Year 1925 AD")
        #expect(calendar.math.weekdayName(forEpochDay: 0) == "Thursday")
        #expect(calendar.moons.count == 1 && calendar.leapYears?.skipsCenturies == true)
    }

    @Test func undoTakesTheWholeCampaignBack() async throws {
        _ = campaign(for: try starter("Cortex Prime"))
        try await Task.sleep(for: .milliseconds(50))
        context.undoManager?.undo()
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<Campaign>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Quill.Tag>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Track>()) == 0)
    }
}
