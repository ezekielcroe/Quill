import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import Quill

/// Nothing reaches a player unless it was shared with them.
@MainActor
@Suite("Sharing")
struct SharingTests {
    let context: ModelContext
    let campaign: Campaign
    let ana: Player
    let ben: Player
    let event: CalendarEvent
    let thread: StoryThread
    let track: Track
    let letter: Handout

    private var shareable: [any Shareable] { [event, thread, track, letter] }

    /// One of everything, linked together the way the app does it. Every
    /// piece of text contains "secret", so a leak shows up on the page.
    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale", description: "secret plot")
        context.insert(campaign)
        campaign.calendarSystem = CalendarPlan.earth(1200)
        campaign.calendarSystem?.currentEpochDay = 4242

        ana = Player(name: "Ana")
        ben = Player(name: "Ben")
        for player in [ana, ben] { context.insert(player); player.campaign = campaign }
        ben.characterName = "secret identity"

        event = CalendarEvent(name: "secret event", text: "secret event text", startEpochDay: 7)
        thread = StoryThread(name: "secret thread", text: "secret thread text")
        track = Track(name: "secret track", limit: 8)
        track.text = "secret track text"
        letter = Handout(name: "secret letter", text: "secret letter text")
        let tag = Quill.Tag(name: "secret cult")
        let note = Note(text: "secret idea\nsecret detail")
        let stat = Stat(name: "secret stat")
        let value = StatValue(text: "secret value")
        for item in [event, thread, track, letter, tag, note, stat, value] as [any PersistentModel] { context.insert(item) }

        event.campaign = campaign
        thread.campaign = campaign
        track.campaign = campaign
        letter.campaign = campaign
        tag.campaign = campaign
        note.campaign = campaign
        stat.campaign = campaign
        value.stat = stat
        value.player = ana

        track.thread = thread
        event.threads = [thread]
        letter.owner = .event(event)
        note.events = [event]
        note.threads = [thread]
        note.tracks = [track]
        note.handouts = [letter]
        event.tags = [tag]
        thread.tags = [tag]
        letter.tags = [tag]
        track.move(by: 1)?.reason = "secret reason"
        try context.save()
    }

    /// Everything the player's browser is ever given.
    private func page(for player: Player) -> String {
        PlayerPage.live(PlayerNotes(campaign: campaign, player: player), path: "/\(player.linkToken)")
            + PlayerPage.saved(campaign: campaign, player: player)
    }

    private func share(_ item: any Shareable, with audience: Audience) {
        ShareService.setAudience(audience, for: item, in: campaign, context: context)
    }

    // MARK: Who it is shared with

    @Test func removedPlayersAreNoLongerMentioned() throws {
        let cy = Player(name: "Cy")
        context.insert(cy)
        cy.campaign = campaign
        share(letter, with: .only([ana.id, ben.id, cy.id]))
        #expect(letter.audience.shortNames(in: campaign) == "3 players")

        context.delete(cy)
        try context.save()
        #expect(letter.audience.shortNames(in: campaign) == "Ana and Ben")
    }

    @Test func leavingOutTheLastPlayerMakesItGMOnly() {
        let gone = UUID()
        let audience = Audience.only([ana.id, gone])
        #expect(audience.setting(ana.id, isIncluded: false, roster: campaign.roster) == .gmOnly)
        #expect(audience.setting(ben.id, isIncluded: true, roster: campaign.roster) == .only([ana.id, ben.id]))
        #expect(Audience.party.setting(ana.id, isIncluded: true, roster: campaign.roster) == .only([ana.id]))
    }

    // MARK: Defaults

    @Test func newItemsStayWithTheGM() {
        #expect(!page(for: ana).contains("secret"))
    }

    @Test func unreadableSettingsStayWithTheGM() {
        for item in shareable { item.audienceData = Data("not a setting".utf8) }
        #expect(!page(for: ana).contains("secret"))
    }

    // MARK: Sharing one thing

    @Test func eachItemReachesOnlyItsPlayer() {
        for item in shareable {
            share(item, with: .only([ana.id]))
            #expect(page(for: ana).contains(item.name), "\(item.name) should reach Ana")
            #expect(page(for: ana).contains(item.text), "\(item.text) should reach Ana")
            #expect(!page(for: ben).contains("secret"), "\(item.name) should not reach Ben")
            for other in shareable where other.id != item.id {
                #expect(!page(for: ana).contains(other.name), "\(item.name) named \(other.name)")
                #expect(!page(for: ana).contains(other.id.uuidString), "\(item.name) hinted at \(other.name)")
            }
            share(item, with: .gmOnly)
            #expect(!page(for: ana).contains("secret"), "\(item.name) should be taken back")
        }
    }

    @Test func someThingsAreNeverShown() {
        for item in shareable { share(item, with: .party) }
        let page = page(for: ana)
        #expect(page.contains("secret thread"))
        for hidden in ["secret cult", "secret idea", "secret detail", "secret reason", "secret plot",
                       "secret stat", "secret value", "secret identity"] {
            #expect(!page.contains(hidden), "\(hidden) was shown")
        }
    }

    @Test func theDateIsShownOnlyWhenShared() throws {
        let date = try #require(campaign.calendarSystem?.displayString(forEpochDay: 4242))
        #expect(!page(for: ana).contains(date))
        campaign.calendarSystem?.isDateShared = true
        #expect(page(for: ana).contains(date))
        #expect(PlayerNotes(campaign: campaign, player: ana).moons.isEmpty)
    }

    /// The moon goes with the date. A moon's name is the GM's own text.
    @Test func theMoonIsShownWithTheDate() throws {
        let calendar = try #require(campaign.calendarSystem)
        var pale = Moon(name: "Pale", cycle: 28, newMoon: 0), red = Moon(name: "<b>Red", cycle: 12, newMoon: 0)
        pale.set(.full, on: 4242)
        red.set(.firstQuarter, on: 4242)
        calendar.moons = [pale]
        #expect(!page(for: ana).contains("Full moon"))

        calendar.isDateShared = true
        #expect(page(for: ana).contains("<br>Full moon</p>"))
        calendar.moons = [pale, red]
        #expect(page(for: ana).contains("<br>Pale: Full moon<br>&lt;b&gt;Red: First quarter</p>"))
        calendar.isDateShared = false
        for hidden in ["Pale", "Red", "Full moon"] { #expect(!page(for: ana).contains(hidden)) }
    }

    @Test func archivedItemsAreNotShown() {
        for item in shareable {
            share(item, with: .party)
            item.isArchived = true
        }
        #expect(!page(for: ana).contains("secret"))
    }

    @Test func restoredItemsComeBackAsGMOnly() {
        for item in shareable {
            share(item, with: .party)
            context.performUndoable("Archive Item") { item.isArchived = true }
            context.undoManager?.removeAllActions()
            context.performUndoable("Restore Item") { ShareService.restore(item, context: context) }
            #expect(!item.isArchived)
            #expect(item.audience == .gmOnly)
            #expect(campaign.shareHistory.first?.summary(in: campaign) == "Taken back from the party")
        }
        #expect(!page(for: ana).contains("secret"))
        #expect(context.undoManager?.undoActionName == "Restore Item")
        context.undoManager?.undo()
        #expect(letter.isArchived && letter.audience == .party)
    }

    @Test func restoringWhatWasNeverSharedAddsNoHistory() {
        letter.isArchived = true
        ShareService.restore(letter, context: context)
        #expect(!letter.isArchived)
        #expect(campaign.shareHistory.isEmpty)
    }

    // MARK: History

    @Test func historyRecordsWhoGainedAndLostAccess() {
        share(letter, with: .only([ana.id]))
        share(letter, with: .party)
        share(letter, with: .only([ben.id]))
        share(letter, with: .gmOnly)
        share(letter, with: .gmOnly)

        let lines = campaign.shareHistory.reversed().map { "\($0.isTakenBack ? "-" : "+")\($0.audience.names(in: campaign))" }
        #expect(lines == ["+Ana", "+Ben", "-Ana", "-Ben"])
    }

    @Test func historyNamesPlayersEvenOneCalledParty() throws {
        share(letter, with: .only([ana.id]))
        ana.name = "Party"
        #expect(campaign.shareHistory.first?.summary(in: campaign) == "Shared with Party")
        share(letter, with: .party)
        share(letter, with: .gmOnly)
        #expect(campaign.shareHistory.first?.summary(in: campaign) == "Taken back from the party")
        share(letter, with: .only([ben.id]))
        context.delete(ben)
        try context.save()
        #expect(campaign.shareHistory.first?.summary(in: campaign) == "Shared with a removed player")
    }

    @Test func undoTakesBackTheShareAndItsHistory() throws {
        share(letter, with: .party)
        #expect(campaign.shareHistory.count == 1)
        context.undoManager?.undo()
        #expect(letter.audience == .gmOnly)
        #expect(campaign.shareHistory.isEmpty)
        #expect(try context.fetch(FetchDescriptor<ShareRecord>()).isEmpty)
    }

    // MARK: Pictures

    @Test func importedPicturesAreShrunkAndLoseTheirLocation() throws {
        let canvas = try #require(CGContext(data: nil, width: 3000, height: 1500, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(),
                                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let original = NSMutableData()
        let writer = try #require(CGImageDestinationCreateWithData(original, UTType.jpeg.identifier as CFString, 1, nil))
        let location = [kCGImagePropertyGPSLatitude: 1.35, kCGImagePropertyGPSLatitudeRef: "N"] as CFDictionary
        CGImageDestinationAddImage(writer, try #require(canvas.makeImage()),
                                   [kCGImagePropertyGPSDictionary: location] as CFDictionary)
        #expect(CGImageDestinationFinalize(writer))

        func properties(_ data: Data) throws -> [CFString: Any] {
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        }
        #expect(try properties(original as Data)[kCGImagePropertyGPSDictionary] != nil)

        let imported = try properties(try #require(ImageImport.jpeg(from: original as Data)))
        #expect(imported[kCGImagePropertyGPSDictionary] == nil)
        #expect(imported[kCGImagePropertyPixelWidth] as? Int == 2048)
        #expect(imported[kCGImagePropertyPixelHeight] as? Int == 1024)
        #expect(ImageImport.jpeg(from: Data("not an image".utf8)) == nil)
    }
}
