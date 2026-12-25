import Foundation
import SwiftData
import Testing
@testable import Quill

/// How the parts of a campaign behave and hold together.
@MainActor
@Suite("Campaign")
struct CampaignTests {
    let context: ModelContext
    let campaign: Campaign

    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale")
        context.insert(campaign)
    }

    private func add<Item: PersistentModel>(_ item: Item, _ campaignPath: ReferenceWritableKeyPath<Item, Campaign?>) -> Item {
        context.insert(item)
        item[keyPath: campaignPath] = campaign
        return item
    }

    private func left<Item: PersistentModel>(_ type: Item.Type) throws -> Int {
        try context.fetchCount(FetchDescriptor<Item>())
    }

    // MARK: Tracks

    @Test func segmentsStayBetweenEmptyAndFull() {
        let track = add(Track(name: "The Watch", limit: 3), \.campaign)
        #expect(track.move(by: -1) == nil)
        for _ in 0..<5 { track.move(by: 1) }
        #expect(track.summary == "3 of 3")
        #expect(track.isComplete)
        #expect(track.steps?.count == 3)
        track.move(by: -1)
        #expect(track.summary == "2 of 3")
        #expect(!track.isComplete)
    }

    @Test func numbersKeepGoingUnlessTheyHaveAMaximum() {
        let danger = add(Track(name: "Danger", shape: .number), \.campaign)
        for _ in 0..<30 { danger.move(by: 1) }
        #expect(danger.summary == "30")
        #expect(!danger.isComplete)
        let fear = add(Track(name: "Fear", shape: .number, limit: 12), \.campaign)
        fear.move(by: 99)
        #expect(fear.summary == "12 of 12")
        fear.limit = 6
        #expect(fear.summary == "6 of 6")
    }

    @Test func dicePoolsGrowShrinkAndStayInOrder() {
        let doom = add(Track(name: "Doom", shape: .dice), \.campaign)
        #expect(doom.summary == "No dice")
        doom.setDice([.d8, .d6])
        #expect(doom.summary == "d6 d8")
        doom.setDice([.d6, Die.d8.larger].compactMap { $0 })
        #expect(doom.summary == "d6 d10")
        #expect(Die.d12.larger == nil)
        #expect(Die.d4.smaller == nil)
    }

    @Test func undoingAMoveLeavesNothingBehind() throws {
        let track = add(Track(name: "The Watch", limit: 6), \.campaign)
        track.move(by: 1)
        track.move(by: 2)
        track.undoLastStep()
        try context.save()
        #expect(track.summary == "1 of 6")
        #expect(try left(TrackStep.self) == 1)
        track.move(by: 1)
        #expect(track.summary == "2 of 6")
    }

    @Test func undoReversesAMove() throws {
        let track = add(Track(name: "The Watch", limit: 6), \.campaign)
        try context.save()
        context.undoManager?.removeAllActions()
        context.performUndoable("Move Track") { _ = track.move(by: 1) }
        context.undoManager?.undo()
        #expect(track.summary == "0 of 6")
        #expect(try left(TrackStep.self) == 0)
    }

    // MARK: Notes

    @Test func theFirstLineOfANoteIsItsTitle() {
        let note = Note(text: "\n  Mo owes the cult money \nSince the flood.\n\nAsk about the boat.\n")
        #expect(note.title == "Mo owes the cult money")
        #expect(note.body == "Since the flood.\n\nAsk about the boat.")
        #expect(Note(text: "One line").body.isEmpty)
        #expect(Note().title.isEmpty)
    }

    @Test func aNoteKnowsWhatCameOfIt() throws {
        let note = add(Note(text: "Bell rings under the lake"), \.campaign)
        #expect(!note.isUsed)
        let event = add(CalendarEvent(name: "The bell"), \.campaign)
        let letter = add(Handout(name: "Rumour"), \.campaign)
        note.events = [event]
        note.handouts = [letter]
        try context.save()
        #expect(note.isUsed)
        #expect(event.notes == [note])

        context.delete(note)
        try context.save()
        #expect(campaign.allEvents == [event])
        #expect(campaign.allHandouts == [letter])
    }

    // MARK: Links

    @Test func anEventCanMoveSeveralThreads() throws {
        let event = add(CalendarEvent(name: "The bell"), \.campaign)
        let first = add(StoryThread(name: "The lake"), \.campaign)
        let second = add(StoryThread(name: "The cult"), \.campaign)
        event.toggleLink(to: first)
        event.toggleLink(to: second)
        try context.save()
        #expect(first.events == [event])
        #expect(second.events == [event])
        event.toggleLink(to: first)
        try context.save()
        #expect(first.events?.isEmpty == true)
        #expect(event.threads == [second])
    }

    @Test func deletingAThreadTakesItsTracksAndKeepsTheRest() throws {
        let thread = add(StoryThread(name: "The cult"), \.campaign)
        let track = add(Track(name: "Ritual"), \.campaign)
        track.thread = thread
        track.move(by: 1)
        let event = add(CalendarEvent(name: "The bell"), \.campaign)
        event.toggleLink(to: thread)
        let letter = add(Handout(name: "Torn letter"), \.campaign)
        letter.owner = .thread(thread)
        try context.save()

        context.delete(thread)
        try context.save()
        #expect(campaign.allTracks.isEmpty)
        #expect(try left(TrackStep.self) == 0)
        #expect(campaign.allEvents == [event])
        #expect(campaign.allHandouts == [letter])
        #expect(letter.owner == nil)
    }

    @Test func aHandoutHasOneOwner() {
        let thread = add(StoryThread(name: "The cult"), \.campaign)
        let event = add(CalendarEvent(name: "The bell"), \.campaign)
        let letter = add(Handout(name: "Torn letter"), \.campaign)
        letter.owner = .thread(thread)
        letter.owner = .event(event)
        #expect(letter.thread == nil)
        #expect(letter.owner?.name == "The bell")
    }

    @Test func tagsAreReusedByName() throws {
        let person = campaign.addTag(named: "Person")
        #expect(campaign.addTag(named: "person") == person)
        #expect(campaign.addTag(named: "Place").color != person.color)
        let note = add(Note(text: "Mo"), \.campaign)
        note.tags = [person]
        try context.save()
        context.delete(person)
        try context.save()
        #expect(note.tags?.isEmpty == true)
        #expect(campaign.sortedTags.map(\.name) == ["Place"])
    }

    @Test func deletingACampaignTakesEverything() throws {
        let player = add(Player(name: "Ana"), \.campaign)
        let stat = add(Stat(name: "HP", kind: .pool), \.campaign)
        let value = StatValue(number: 24, maximum: 31)
        context.insert(value)
        value.stat = stat
        value.player = player
        campaign.calendarSystem = .gregorian()
        add(Track(name: "Ritual"), \.campaign).move(by: 1)
        for item in [add(CalendarEvent(name: "The bell"), \.campaign), add(StoryThread(name: "The cult"), \.campaign),
                     add(Handout(name: "Torn letter"), \.campaign)] as [any Shareable] {
            ShareService.setAudience(.party, for: item, in: campaign, context: context)
        }
        _ = add(Note(text: "Mo"), \.campaign)
        _ = campaign.addTag(named: "Person")
        try context.save()

        context.delete(campaign)
        try context.save()
        for type in [Campaign.self, Note.self, Quill.Tag.self, CalendarSystem.self, CalendarEvent.self, StoryThread.self,
                     Track.self, TrackStep.self, Handout.self, Player.self, Stat.self, StatValue.self,
                     ShareRecord.self] as [any PersistentModel.Type] {
            #expect(try left(type) == 0, "\(type) was left behind")
        }
    }

    // MARK: Dates

    @Test func eventsHappenOnEveryDayTheyCover() {
        let festival = CalendarEvent(name: "Festival", startEpochDay: 10)
        #expect(festival.happens(on: 10))
        #expect(!festival.happens(on: 11))
        festival.endEpochDay = 12
        #expect(festival.happens(on: 12))
        #expect(!festival.happens(on: 13))
        #expect(!CalendarEvent(name: "Someday").happens(on: 0))
    }

    @Test func eventDatesReadAsADayOrARange() {
        let calendar = CalendarSystem.gregorian(startingYear: 412)
        let festival = CalendarEvent(name: "Festival", startEpochDay: 0)
        #expect(calendar.displayString(for: festival) == "Day 1 of January, Year 412 AD")
        festival.endEpochDay = 2
        #expect(calendar.displayString(for: festival) == "Day 1 of January, Year 412 AD to Day 3 of January, Year 412 AD")
        #expect(calendar.displayString(for: CalendarEvent(name: "Someday")) == nil)
    }

    @Test func aNewCalendarLeavesTheEraOut() {
        let calendar = CalendarSystem()
        calendar.months = [CalendarMonth(name: "Thaw", dayCount: 30, sortOrder: 0)]
        #expect(calendar.displayString(forEpochDay: calendar.currentEpochDay) == "Day 1 of Thaw, Year 1")
    }

    // MARK: Getting around

    @Test func openingAScreenThatIsAlreadyOpenGoesBackToIt() {
        let router = Router()
        let thread = Destination.thread(UUID()), event = Destination.event(UUID())
        router.open(thread)
        router.open(event)
        router.open(thread)
        #expect(router.path == [thread])
    }

    @Test func jumpingGivesTheWayBackTheSidebarWould() {
        let router = Router()
        let track = Destination.track(UUID())
        router.jump(to: track)
        #expect(router.root == .threads)
        router.sectionAppeared(.table)
        #expect(router.path.isEmpty, "The section being left should not open it")
        router.sectionAppeared(.threads)
        #expect(router.path == [track])

        router.root = .threads
        #expect(router.path.isEmpty, "Tapping the same row again should go back to the list")
        router.sectionAppeared(.threads)
        #expect(router.path.isEmpty, "Coming back to the list should not open it again")
    }

    @Test func jumpingInsideASectionOpensTheScreenAtOnce() {
        let router = Router()
        router.jump(to: .shareHistory)
        #expect(router.path == [.shareHistory])
    }

    @Test func choosingAnotherSectionCancelsAJump() {
        let router = Router()
        router.jump(to: .event(UUID()))
        router.root = .handouts
        router.root = .calendar
        router.sectionAppeared(.calendar)
        #expect(router.path.isEmpty)
    }
}
