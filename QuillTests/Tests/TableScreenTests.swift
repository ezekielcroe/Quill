import Foundation
import SwiftData
import Testing
@testable import Quill

/// What the Table screen offers the GM during a session.
@MainActor
@Suite("Table screen")
struct TableScreenTests {
    let context: ModelContext
    let campaign: Campaign
    let ana: Player
    let ben: Player

    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale")
        context.insert(campaign)
        campaign.calendarSystem = CalendarPlan.earth(2026)
        ana = Player(name: "Ana")
        ben = Player(name: "Ben")
        for player in [ana, ben] { context.insert(player); player.campaign = campaign }
        try context.save()
    }

    /// Adds a handout. Later ones were worked on more recently.
    private func handout(_ name: String, age: TimeInterval = 0) -> Handout {
        let handout = Handout(name: name)
        context.insert(handout)
        handout.campaign = campaign
        handout.modifiedAt = .now.addingTimeInterval(-age)
        return handout
    }

    private func event(_ name: String, day: Int?, until end: Int? = nil) -> CalendarEvent {
        let event = CalendarEvent(name: name, startEpochDay: day)
        event.endEpochDay = end
        context.insert(event)
        event.campaign = campaign
        return event
    }

    private func share(_ item: any Shareable, with audience: Audience) {
        ShareService.setAudience(audience, for: item, in: campaign, context: context)
    }

    private var ready: [String] { campaign.readyToShare.map(\.name) }
    private var shared: [String] { campaign.sharedNow.map(\.item.name) }

    // MARK: Sharing

    @Test func aHandoutMovesFromReadyToSharedAndBack() {
        let letter = handout("Letter"), map = handout("Map", age: 60)
        #expect(ready == ["Letter", "Map"])
        #expect(shared.isEmpty)

        share(map, with: .only([ana.id]))
        #expect(ready == ["Letter"])
        #expect(shared == ["Map"])

        share(letter, with: .party)
        #expect(ready.isEmpty)
        #expect(shared == ["Letter", "Map"])

        share(letter, with: .gmOnly)
        #expect(ready == ["Letter"])
        #expect(shared == ["Map"])
    }

    @Test func givingSomethingToAnotherPlayerBringsItToTheTop() {
        let letter = handout("Letter"), map = handout("Map")
        share(letter, with: .only([ana.id]))
        share(map, with: .party)
        #expect(shared == ["Map", "Letter"])
        share(letter, with: .only([ana.id, ben.id]))
        #expect(shared == ["Letter", "Map"])
        // Taking it from one player isn't news.
        share(map, with: .only([ana.id]))
        #expect(shared == ["Letter", "Map"])
    }

    @Test func todaysHandoutsComeFirst() {
        _ = handout("Newest")
        let logbook = handout("Logbook", age: 600)
        logbook.owner = .event(event("The bell rings", day: 9, until: 10))
        #expect(ready == ["Newest", "Logbook"])
        campaign.calendarSystem?.currentEpochDay = 10
        #expect(ready == ["Logbook", "Newest"])
    }

    @Test func archivedHandoutsAreInNeitherList() {
        let letter = handout("Letter"), map = handout("Map")
        share(map, with: .party)
        letter.isArchived = true
        map.isArchived = true
        #expect(ready.isEmpty)
        #expect(shared.isEmpty)
    }

    @Test func whatARemovedPlayerHadIsReadyAgain() throws {
        let letter = handout("Letter")
        share(letter, with: .only([ben.id]))
        #expect(shared == ["Letter"])
        context.delete(ben)
        try context.save()
        #expect(ready == ["Letter"])
        #expect(shared.isEmpty)
    }

    @Test func everythingPlayersCanSeeIsListed() {
        let bell = event("The bell rings", day: 9)
        let thread = StoryThread(name: "The cult")
        let track = Track(name: "The Watch")
        context.insert(thread); thread.campaign = campaign
        context.insert(track); track.campaign = campaign
        for item in [bell, thread, track] as [any Shareable] { share(item, with: .party) }
        #expect(shared == ["The Watch", "The cult", "The bell rings"])
    }

    // MARK: In play

    @Test func onlyWhatIsInPlayIsListed() {
        let (open, over) = (StoryThread(name: "Open"), StoryThread(name: "Over"))
        for thread in [open, over] { context.insert(thread); thread.campaign = campaign }
        over.isResolved = true
        for (name, thread) in [("With open", open), ("With over", over), ("Alone", nil)] {
            let track = Track(name: name)
            context.insert(track)
            track.campaign = campaign
            track.thread = thread
        }
        #expect(campaign.openThreads.map(\.name) == ["Open"])
        #expect(campaign.looseTracks.map(\.name) == ["Alone"])
        campaign.looseTracks[0].isArchived = true
        #expect(campaign.looseTracks.isEmpty)
    }

    @Test func eventsTodayAndNext() {
        _ = event("Someday", day: nil)
        _ = event("Fair", day: 12, until: 14)
        _ = event("Bell", day: 9)
        #expect(campaign.events(on: 0).isEmpty)
        #expect(campaign.nextEvent(after: 0)?.name == "Bell")
        #expect(campaign.events(on: 9).map(\.name) == ["Bell"])
        #expect(campaign.nextEvent(after: 9)?.name == "Fair")
        #expect(campaign.events(on: 13).map(\.name) == ["Fair"])
        #expect(campaign.nextEvent(after: 13) == nil)
    }

    // MARK: Layout

    /// Otherwise the columns would leave room for stats that aren't there.
    @Test func statsNeedPlayersToBeShown() throws {
        #expect(!campaign.hasStatsToShow)
        _ = campaign.addStat(named: "HP")
        #expect(campaign.hasStatsToShow)
        for player in [ana, ben] { context.delete(player) }
        try context.save()
        #expect(!campaign.hasStatsToShow)
    }

    @Test(arguments: [1, 2, 3, 5], [true, false])
    func everyPanelHasOnePlace(columns: Int, hasStats: Bool) {
        let placed = TablePanel.columns(columns, hasStats: hasStats).joined()
        let expected = TablePanel.allCases.filter { hasStats || $0 != .stats || columns == 1 }
        #expect(placed.count == expected.count)
        #expect(Set(placed) == Set(expected))
        #expect(TablePanel.columns(columns, hasStats: hasStats).count == min(columns, 3))
    }
}
