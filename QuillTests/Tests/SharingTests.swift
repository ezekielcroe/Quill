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
    let secrets: TraitGroup
    let truth: PropertyDefinition
    let vex: EntityInstance
    let mo: EntityInstance
    let thread: StoryThread
    let clock: ProgressClock
    let event: CalendarEvent
    let mechanic: ResolutionMechanic
    let letter: Handout

    /// One of everything, made the way the app makes it. Every piece of text
    /// contains "secret", so a leak shows up in the raw payload.
    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale", description: "secret plot")
        campaign.calendarSystem = .gregorian(startingYear: 1200)
        campaign.calendarSystem?.currentEpochDay = 4242
        context.insert(campaign)

        ana = Player(name: "Ana")
        ben = Player(name: "Ben")
        for player in [ana, ben] { context.insert(player); player.campaign = campaign }

        secrets = TraitGroup(name: "secret section", description: "secret section notes")
        context.insert(secrets)
        secrets.campaign = campaign
        truth = PropertyDefinition(name: "secret property", type: .text, description: "secret property notes")
        context.insert(truth)
        truth.traitGroup = secrets

        let type = EntityType(name: "secret type", description: "secret type notes")
        context.insert(type)
        type.campaign = campaign
        type.attach(secrets)

        vex = EntityInstance(name: "secret Vex", entityType: type, campaign: campaign)
        mo = EntityInstance(name: "secret Mo", entityType: type, campaign: campaign)
        for entity in [vex, mo] {
            context.insert(entity)
            entity.instanceDescription = "secret description"
            entity.gmNotes = "GM's own note"
            entity.getOrCreateValue(for: truth).textValue = "secret value"
        }

        thread = StoryThread(name: "secret thread")
        clock = ProgressClock(name: "secret clock", description: "secret clock notes", thread: thread)
        let eventType = EventType(name: "secret event type", iconName: "star", colorHex: "#000000", sortOrder: 0)
        event = CalendarEvent(name: "secret event", startEpochDay: 7, eventType: eventType)
        mechanic = ResolutionMechanic(name: "secret mechanic")
        letter = Handout(name: "secret letter", text: "secret letter text")
        context.insert(thread); context.insert(clock); context.insert(eventType)
        context.insert(event); context.insert(mechanic); context.insert(letter)
        thread.campaign = campaign
        clock.campaign = campaign
        eventType.campaign = campaign
        event.campaign = campaign
        mechanic.campaign = campaign
        letter.campaign = campaign
        thread.addCastMember(vex)
        event.linkEntity(vex)
        event.linkThread(thread)
        try context.save()
    }

    private func raw(for player: Player) throws -> String {
        String(decoding: try PushSerializer.serialize(campaign: campaign, for: player.id), as: UTF8.self)
    }

    private func push(for player: Player) throws -> PayloadV2.Push {
        try PayloadV2.decode(try PushSerializer.serialize(campaign: campaign, for: player.id))
    }

    private func share(_ item: some Shareable, with audience: Audience) {
        ShareService.setAudience(audience, for: item, in: campaign, context: context)
    }

    // MARK: Defaults

    @Test func newItemsStayWithTheGM() throws {
        let payload = try raw(for: ana)
        #expect(!payload.contains("secret"))
        #expect(!payload.contains("GM's own note"))
        #expect(!payload.contains("4242"))
    }

    @Test func unreadableSettingsStayWithTheGM() throws {
        let junk = Data("not a setting".utf8)
        secrets.audience = .party
        for item in [vex, mo] { item.audienceData = junk }
        thread.audienceData = junk
        clock.audienceData = junk
        event.audienceData = junk
        mechanic.audienceData = junk
        letter.audienceData = junk
        #expect(try !raw(for: ana).contains("secret"))
    }

    @Test func unreadableSectionSettingsHideTheSection() throws {
        secrets.audience = .party
        vex.audience = .party
        #expect(try raw(for: ana).contains("secret value"))
        vex.audienceOverridesData = Data("not a setting".utf8)
        #expect(try !raw(for: ana).contains("secret value"))
    }

    // MARK: Sharing one thing

    @Test func eachItemReachesOnlyItsPlayer() throws {
        func check(_ item: some Shareable) throws {
            share(item, with: .only([ana.id]))
            #expect(try raw(for: ana).contains(item.name), "\(item.name) should reach Ana")
            #expect(try !raw(for: ben).contains("secret"), "\(item.name) should not reach Ben")
            share(item, with: .gmOnly)
            #expect(try !raw(for: ana).contains("secret"), "\(item.name) should be taken back")
        }
        try check(vex)
        try check(thread)
        try check(clock)
        try check(event)
        try check(mechanic)
        try check(letter)
    }

    @Test func sharingAnEntityKeepsItsSectionsAndNotesBack() throws {
        share(vex, with: .party)
        let payload = try raw(for: ana)
        #expect(payload.contains("secret Vex"))
        #expect(payload.contains("secret description"))
        #expect(!payload.contains("GM's own note"))
        #expect(!payload.contains("secret section"))
        #expect(!payload.contains("secret property"))
        #expect(!payload.contains("secret value"))
        #expect(!payload.contains("secret type notes"))
    }

    @Test func aSectionCanBeSharedOnOneEntity() throws {
        share(vex, with: .party)
        share(mo, with: .party)
        ShareService.setAudience(.only([ana.id]), forSection: secrets, on: vex, in: campaign, context: context)

        let push = try push(for: ana)
        #expect(push.traitGroups.map(\.name) == ["secret section"])
        #expect(push.entities.first { $0.name == "secret Vex" }?.values.map(\.textValue) == ["secret value"])
        #expect(push.entities.first { $0.name == "secret Mo" }?.values.isEmpty == true)
        #expect(try !raw(for: ben).contains("secret section"))
    }

    @Test func aSharedSectionOnAHiddenEntityStaysHidden() throws {
        ShareService.setAudience(.party, forSection: secrets, on: vex, in: campaign, context: context)
        #expect(try !raw(for: ana).contains("secret"))
    }

    @Test func linkedNamesOfHiddenEntitiesAreRemoved() throws {
        letter.text = "Signed by [[entity:\(vex.id.uuidString)|the masked duke]]"
        share(letter, with: .party)
        #expect(try push(for: ana).handouts.first?.text == "Signed by (unknown)")
        #expect(try !raw(for: ana).contains(vex.id.uuidString))
        share(vex, with: .party)
        #expect(try push(for: ana).handouts.first?.text == "Signed by the masked duke")
    }

    @Test func aHandoutNamesItsOwnerOnlyWhenThatIsShared() throws {
        letter.owner = .entity(vex)
        share(letter, with: .party)
        #expect(try push(for: ana).handouts.first?.entityID == nil)
        share(vex, with: .party)
        #expect(try push(for: ana).handouts.first?.entityID == vex.id.uuidString)
    }

    @Test func theDateIsSentOnlyWhenShared() throws {
        #expect(try push(for: ana).calendar?.currentEpochDay == nil)
        campaign.calendarSystem?.isDateShared = true
        #expect(try push(for: ana).calendar?.currentEpochDay == 4242)
    }

    @Test func archivedItemsAreNotSent() throws {
        share(letter, with: .party)
        letter.isArchived = true
        #expect(try !raw(for: ana).contains("secret"))
    }

    // MARK: History

    @Test func historyRecordsWhoGainedAndLostAccess() throws {
        share(letter, with: .only([ana.id]))
        share(letter, with: .party)
        share(letter, with: .only([ben.id]))
        share(letter, with: .gmOnly)
        share(letter, with: .gmOnly)

        let lines = campaign.shareHistory.reversed().map { "\($0.isTakenBack ? "-" : "+")\($0.audience.names(in: campaign))" }
        #expect(lines == ["+Ana", "+Ben", "-Ana", "-Ben"])
    }

    @Test func aSectionsUsualSettingRecordsOnlySharedEntities() throws {
        share(vex, with: .party)
        ShareService.setUsualAudience(.party, forSection: secrets, in: campaign, context: context)
        #expect(campaign.shareHistory.map(\.itemName) == ["secret Vex: secret section", "secret Vex"])
    }

    @Test func undoTakesBackTheShareAndItsHistory() throws {
        share(letter, with: .party)
        #expect(campaign.shareHistory.count == 1)
        context.undoManager?.undo()
        #expect(letter.audience == .gmOnly)
        #expect(campaign.shareHistory.isEmpty)
        #expect(try context.fetch(FetchDescriptor<ShareRecord>()).isEmpty)
    }

    @Test func deletingAnOwnerKeepsItsHandouts() throws {
        letter.owner = .entity(vex)
        try context.save()
        context.delete(vex)
        try context.save()
        #expect(campaign.allHandouts.map(\.name) == ["secret letter"])
        #expect(letter.owner == nil)
    }

    // MARK: Images

    @Test func importedImagesAreShrunkAndLoseTheirLocation() throws {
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
