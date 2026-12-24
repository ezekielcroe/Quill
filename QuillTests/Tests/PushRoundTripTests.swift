import Testing
import Foundation
import SwiftData
@testable import Quill

// MARK: - Push Round Trip

@MainActor
@Suite("Push round trip")
struct PushRoundTripTests {

    struct Fixture {
        let context: ModelContext
        let campaign: Campaign
        let alice: Player
        let bob: Player
        let hero: EntityInstance
        let villain: EntityInstance
        let secretNote: EntityInstance
        let publicThread: StoryThread
        let secretThread: StoryThread
        let hiddenThreadClock: ProgressClock
        let statsGroup: TraitGroup
        let secretsGroup: TraitGroup
        let gmOnlyProp: PropertyDefinition
        let aliceOnlyProp: PropertyDefinition
        let strengthProp: PropertyDefinition
    }

    /// GM campaign exercising every filter dimension:
    /// - entity type "Note" is gmOnly (whole entities hidden)
    /// - trait group "Secrets" defaults gmOnly, revealed to Alice on hero
    /// - property "GM Notes" is gmOnly inside a party group
    /// - property "Destiny" is players([alice]) only
    /// - thread "Conspiracy" is gmOnly, owning a party-visible clock
    private func makeFixture() throws -> Fixture {
        let container = try QuillContainer.makeInMemory()
        let context = container.mainContext

        let campaign = Campaign(name: "Ironvale")
        campaign.calendarSystem = CalendarSystem.gregorian(startingYear: 1200)
        context.insert(campaign)
        SeedService.seedDefaultEventTypes(into: campaign, context: context)

        let alice = Player(name: "Alice"), bob = Player(name: "Bob")
        alice.campaign = campaign; bob.campaign = campaign
        context.insert(alice); context.insert(bob)

        // Schema
        let stats = TraitGroup(name: "Stats", audience: .party)
        stats.campaign = campaign; context.insert(stats)
        let strength = PropertyDefinition(name: "Strength", type: .number, audience: .party)
        strength.traitGroup = stats
        let gmNotes = PropertyDefinition(name: "GM Notes", type: .text, audience: .gmOnly)
        gmNotes.traitGroup = stats
        let destiny = PropertyDefinition(name: "Destiny", type: .text, audience: .only([alice.id]))
        destiny.traitGroup = stats
        for def in [strength, gmNotes, destiny] { context.insert(def) }

        let secrets = TraitGroup(name: "Secrets", audience: .gmOnly)
        secrets.campaign = campaign; context.insert(secrets)
        let weakness = PropertyDefinition(name: "Weakness", type: .text, audience: .party)
        weakness.traitGroup = secrets; context.insert(weakness)

        let characterType = EntityType(name: "Character")
        characterType.campaign = campaign; context.insert(characterType)
        characterType.attach(stats)
        characterType.attach(secrets)

        let noteType = EntityType(name: "Note")
        noteType.defaultAudience = .gmOnly
        noteType.campaign = campaign; context.insert(noteType)

        // Entities
        let hero = EntityInstance(name: "Bram", entityType: characterType, campaign: campaign)
        let villain = EntityInstance(name: "Vex", entityType: characterType, campaign: campaign)
        let secretNote = EntityInstance(name: "Betrayal plan", entityType: noteType, campaign: campaign)
        for e in [hero, villain, secretNote] { context.insert(e) }

        hero.getOrCreateValue(for: strength).numberValue = 14
        hero.getOrCreateValue(for: gmNotes).textValue = "secretly a prince"
        hero.getOrCreateValue(for: destiny).textValue = "will fall"
        hero.getOrCreateValue(for: weakness).textValue = "iron"
        // Reveal hero's Secrets group to Alice only.
        hero.audienceOverrides = [secrets.id: .only([alice.id])]

        villain.getOrCreateValue(for: strength).numberValue = 18

        // Threads and clocks
        let publicThread = StoryThread(name: "Find the heir", audience: .party)
        publicThread.campaign = campaign; context.insert(publicThread)
        publicThread.addCastMember(hero)

        let secretThread = StoryThread(name: "Conspiracy", audience: .gmOnly)
        secretThread.campaign = campaign; context.insert(secretThread)
        secretThread.addCastMember(villain)

        let hiddenThreadClock = ProgressClock(name: "Doom approaches", segments: 6,
                                              thread: secretThread, audience: .party)
        hiddenThreadClock.campaign = campaign; context.insert(hiddenThreadClock)
        hiddenThreadClock.tick(.success)
        hiddenThreadClock.tick(.failure)

        // Events
        let sessionType = campaign.allEventTypes.first { $0.seedKey == "session" }
        let publicEvent = CalendarEvent(name: "Market ambush", startEpochDay: 10, eventType: sessionType)
        publicEvent.audience = .party
        publicEvent.campaign = campaign; context.insert(publicEvent)
        publicEvent.linkEntity(hero, role: .present)
        publicEvent.linkEntity(secretNote, role: .mentioned)   // hidden endpoint
        publicEvent.linkThread(publicThread)
        publicEvent.linkThread(secretThread)                   // hidden endpoint

        let gmEvent = CalendarEvent(name: "Villain plans", startEpochDay: 11)
        gmEvent.audience = .gmOnly
        gmEvent.campaign = campaign; context.insert(gmEvent)

        try context.save()

        return Fixture(context: context, campaign: campaign, alice: alice, bob: bob,
                       hero: hero, villain: villain, secretNote: secretNote,
                       publicThread: publicThread, secretThread: secretThread,
                       hiddenThreadClock: hiddenThreadClock,
                       statsGroup: stats, secretsGroup: secrets,
                       gmOnlyProp: gmNotes, aliceOnlyProp: destiny, strengthProp: strength)
    }

    private func decodePush(for player: Player, fixture: Fixture) throws -> PayloadV2.Push {
        let data = try PushSerializer.serialize(campaign: fixture.campaign, for: player.id)
        return try PayloadV2.decode(data)
    }

    // MARK: Leak checks (raw payload)

    @Test func gmOnlyRecordsNeverShip() throws {
        let f = try makeFixture()
        let push = try decodePush(for: f.bob, fixture: f)

        #expect(!push.entities.contains { $0.id == f.secretNote.id.uuidString })
        #expect(!push.threads.contains { $0.id == f.secretThread.id.uuidString })
        #expect(!push.events.contains { $0.name == "Villain plans" })

        // The raw bytes must not contain hidden strings anywhere.
        let raw = String(decoding: try PushSerializer.serialize(campaign: f.campaign, for: f.bob.id),
                         as: UTF8.self)
        #expect(!raw.contains("Betrayal plan"))
        #expect(!raw.contains("secretly a prince"))
        #expect(!raw.contains("Conspiracy"))
    }

    @Test func perPlayerPropertyFiltering() throws {
        let f = try makeFixture()

        let alicePush = try decodePush(for: f.alice, fixture: f)
        let bobPush = try decodePush(for: f.bob, fixture: f)

        func heroValues(_ push: PayloadV2.Push) -> Set<String> {
            Set(push.entities.first { $0.id == f.hero.id.uuidString }?
                .values.map(\.propertyDefinitionID) ?? [])
        }

        let aliceValues = heroValues(alicePush)
        let bobValues = heroValues(bobPush)

        // Party property ships to both.
        #expect(aliceValues.contains(f.strengthProp.id.uuidString))
        #expect(bobValues.contains(f.strengthProp.id.uuidString))
        // GM-only property inside a party group ships to neither.
        #expect(!aliceValues.contains(f.gmOnlyProp.id.uuidString))
        #expect(!bobValues.contains(f.gmOnlyProp.id.uuidString))
        // Alice-only property ships only to Alice.
        #expect(aliceValues.contains(f.aliceOnlyProp.id.uuidString))
        #expect(!bobValues.contains(f.aliceOnlyProp.id.uuidString))
    }

    @Test func perInstanceOverrideRevealsGroup() throws {
        let f = try makeFixture()
        let alicePush = try decodePush(for: f.alice, fixture: f)
        let bobPush = try decodePush(for: f.bob, fixture: f)

        let weaknessID = f.secretsGroup.sortedProperties.first!.id.uuidString
        let aliceHero = alicePush.entities.first { $0.id == f.hero.id.uuidString }!
        let bobHero = bobPush.entities.first { $0.id == f.hero.id.uuidString }!

        // Secrets revealed to Alice on hero; Bob still blind.
        #expect(aliceHero.values.contains { $0.propertyDefinitionID == weaknessID })
        #expect(!bobHero.values.contains { $0.propertyDefinitionID == weaknessID })
    }

    @Test func linksWithHiddenEndpointsDrop() throws {
        let f = try makeFixture()
        let push = try decodePush(for: f.bob, fixture: f)

        // Link to hidden note entity dropped; link to hero kept.
        #expect(!push.eventEntityLinks.contains { $0.entityID == f.secretNote.id.uuidString })
        #expect(push.eventEntityLinks.contains { $0.entityID == f.hero.id.uuidString })
        // Link to hidden thread dropped; public thread link kept.
        #expect(!push.eventThreadLinks.contains { $0.threadID == f.secretThread.id.uuidString })
        #expect(push.eventThreadLinks.contains { $0.threadID == f.publicThread.id.uuidString })
        // Cast link inside a hidden thread never ships.
        #expect(!push.threadEntityLinks.contains { $0.threadID == f.secretThread.id.uuidString })
    }

    @Test func clockInHiddenThreadShipsUnattributed() throws {
        let f = try makeFixture()
        let push = try decodePush(for: f.bob, fixture: f)

        let clock = push.clocks.first { $0.id == f.hiddenThreadClock.id.uuidString }
        #expect(clock != nil)
        #expect(clock?.threadID == nil)   // ticking, but for what — unknown
        #expect(clock?.fills == ["success", "failure"])
    }

    // MARK: Apply and compare

    @Test func applyRehydratesEverything() throws {
        let f = try makeFixture()
        let push = try decodePush(for: f.alice, fixture: f)

        let playerContainer = try QuillContainer.makeInMemory()
        let playerContext = playerContainer.mainContext
        let result = try PushReceiver.apply(push, hostName: "GM-Mac", context: playerContext)

        let received = result.campaign
        #expect(received.name == "Ironvale")
        #expect(received.isReadOnly)
        #expect(received.calendarSystem?.startingYear == 1200)
        #expect(received.calendarSystem?.currentEpochDay == 0)

        // Entities with values and stable IDs.
        let hero = received.allEntityInstances.first { $0.id == f.hero.id }
        #expect(hero != nil)
        #expect(hero?.entityType?.name == "Character")
        let strengthValue = hero?.propertyValues?.first {
            $0.propertyDefinition?.id == f.strengthProp.id
        }
        #expect(strengthValue?.numberValue == 14)

        // Trait group structure and ordering.
        let type = received.allEntityTypes.first { $0.name == "Character" }
        #expect(type?.orderedTraitGroups.map(\.name) == ["Stats", "Secrets"])

        // Threads, clocks with rebuilt ticks, links.
        #expect(received.allThreads.count == 1)
        let clock = received.allClocks.first { $0.id == f.hiddenThreadClock.id }
        #expect(clock?.segmentFills == [.success, .failure])
        let event = received.allEvents.first { $0.name == "Market ambush" }
        #expect(event?.startEpochDay == 10)
        #expect(event?.linkedEntities.map(\.id) == [f.hero.id])
        #expect(event?.linkedThreads.map(\.id) == [f.publicThread.id])

        // Change report: everything is new on first apply.
        #expect(result.changes.newEntityIDs.contains(f.hero.id))
        #expect(result.changes.newEventIDs.count == 1)
    }

    @Test func secondPushPrunesAndUpdates() throws {
        let f = try makeFixture()
        let playerContainer = try QuillContainer.makeInMemory()
        let playerContext = playerContainer.mainContext

        // First push.
        try PushReceiver.apply(try decodePush(for: f.bob, fixture: f),
                               hostName: "GM", context: playerContext)

        // GM edits: rename villain (touch), archive the public event.
        f.villain.name = "Vex the Cruel"
        f.villain.touch()
        f.campaign.allEvents.first { $0.name == "Market ambush" }?.isArchived = true
        try f.context.save()

        // Second push.
        let result = try PushReceiver.apply(try decodePush(for: f.bob, fixture: f),
                                            hostName: "GM", context: playerContext)

        let received = result.campaign
        #expect(received.allEntityInstances.first { $0.id == f.villain.id }?.name == "Vex the Cruel")
        #expect(result.changes.updatedEntityIDs.contains(f.villain.id))
        // Archived event pruned player-side.
        #expect(!received.allEvents.contains { $0.name == "Market ambush" })
        // No duplicate campaigns.
        let campaigns = try playerContext.fetch(FetchDescriptor<Campaign>())
        #expect(campaigns.count == 1)
    }

    // MARK: Versioning

    @Test func newerPayloadRejectedWithReadableError() throws {
        let json = """
        {"version": 99, "minReaderVersion": 99, "campaignID": "\(UUID().uuidString)"}
        """
        do {
            _ = try PayloadV2.decode(Data(json.utf8))
            Issue.record("Expected rejection")
        } catch let error as PayloadV2.DecodeError {
            guard case .newerThanReader = error else {
                Issue.record("Wrong error: \(error)")
                return
            }
            #expect(error.errorDescription?.contains("newer version") == true)
        }
    }
}
