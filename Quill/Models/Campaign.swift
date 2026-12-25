import Foundation
import SwiftData

// MARK: - Campaign

/// The top-level unit. Owns four peer libraries: schema (trait groups +
/// entity types), entities, threads, and temporal records (calendar,
/// events, clocks). Ownership runs only inside a library; everything
/// across libraries is a link record.
@Model
final class Campaign {
    var id: UUID = UUID()
    var name: String = ""
    var campaignDescription: String = ""
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var sourceRaw: String = CampaignSource.local.rawValue
    var sourceHostName: String?

    // MARK: Relationships — schema library

    @Relationship(deleteRule: .cascade, inverse: \TraitGroup.campaign)
    var traitGroups: [TraitGroup]?

    @Relationship(deleteRule: .cascade, inverse: \EntityType.campaign)
    var entityTypes: [EntityType]?

    // MARK: Relationships — entity library

    @Relationship(deleteRule: .cascade, inverse: \EntityInstance.campaign)
    var entityInstances: [EntityInstance]?

    @Relationship(deleteRule: .cascade, inverse: \ImageAsset.campaign)
    var imageAssets: [ImageAsset]?

    // MARK: Relationships — thread library

    @Relationship(deleteRule: .cascade, inverse: \StoryThread.campaign)
    var threads: [StoryThread]?

    // MARK: Relationships — temporal library

    @Relationship(deleteRule: .cascade, inverse: \CalendarSystem.campaign)
    var calendarSystem: CalendarSystem?

    @Relationship(deleteRule: .cascade, inverse: \CalendarEvent.campaign)
    var events: [CalendarEvent]?

    @Relationship(deleteRule: .cascade, inverse: \ProgressClock.campaign)
    var clocks: [ProgressClock]?

    @Relationship(deleteRule: .cascade, inverse: \EventType.campaign)
    var eventTypes: [EventType]?

    // MARK: Relationships — sharing

    @Relationship(deleteRule: .cascade, inverse: \Handout.campaign)
    var handouts: [Handout]?

    @Relationship(deleteRule: .cascade, inverse: \ShareRecord.campaign)
    var shareRecords: [ShareRecord]?

    // MARK: Relationships — table

    @Relationship(deleteRule: .cascade, inverse: \Player.campaign)
    var players: [Player]?

    @Relationship(deleteRule: .cascade, inverse: \ResolutionMechanic.campaign)
    var resolutionMechanics: [ResolutionMechanic]?

    // MARK: Accessors (nil-coalescing for CloudKit optionality)

    var allTraitGroups: [TraitGroup] { traitGroups ?? [] }
    var allEntityTypes: [EntityType] { entityTypes ?? [] }
    var allEntityInstances: [EntityInstance] { entityInstances ?? [] }
    var allThreads: [StoryThread] { threads ?? [] }
    var allEvents: [CalendarEvent] { events ?? [] }
    var allClocks: [ProgressClock] { clocks ?? [] }
    var allEventTypes: [EventType] { eventTypes ?? [] }
    var allPlayers: [Player] { players ?? [] }
    /// The current roster, in the order the GM added people.
    var activePlayers: [Player] {
        allPlayers.filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }
    }
    var allMechanics: [ResolutionMechanic] { resolutionMechanics ?? [] }
    var allImageAssets: [ImageAsset] { imageAssets ?? [] }
    var allHandouts: [Handout] { handouts ?? [] }
    /// Newest first.
    var shareHistory: [ShareRecord] { (shareRecords ?? []).sorted { $0.date > $1.date } }

    var source: CampaignSource {
        get { CampaignSource(rawValue: sourceRaw) ?? .local }
        set { sourceRaw = newValue.rawValue }
    }

    var isReadOnly: Bool { source == .received }

    func touch() { modifiedAt = Date() }

    init(name: String, description: String = "") {
        self.id = UUID()
        self.name = name
        self.campaignDescription = description
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.sourceRaw = CampaignSource.local.rawValue
    }
}

// MARK: - Player

/// A GM-managed roster entry with a stable identity independent of devices.
/// Peers claim a roster slot on join; the claim persists so reconnects
/// resolve automatically. Audience filtering keys off Player.id.
@Model
final class Player {
    var id: UUID = UUID()
    var name: String = ""
    var colorHex: String = "#3B82F6"
    var isArchived: Bool = false
    var createdAt: Date = Date()

    /// Stable hash of the last MCPeerID that claimed this slot,
    /// used to auto-resolve reconnects. Nil until first claim.
    var claimedPeerKey: String?

    /// The secret part of this player's link to the table page. Whoever has
    /// it reads the page as this player, so it never appears in anything
    /// sent to someone else.
    var linkToken: String = ""

    var campaign: Campaign?

    /// Gives the player a new link. The old one stops working at once.
    func resetLink() { linkToken = Self.newLinkToken() }

    /// 128 random bits, too many to guess.
    private static func newLinkToken() -> String {
        (0..<4).map { _ in String(format: "%08x", UInt32.random(in: .min ... .max)) }.joined()
    }

    init(name: String, colorHex: String = "#3B82F6") {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.createdAt = Date()
        self.linkToken = Self.newLinkToken()
    }
}

extension Player: Archivable {}

// MARK: - Calendar System

/// Calendar structure for a campaign. Dates elsewhere in the model are
/// absolute epoch days (Int); this model owns the structure that turns
/// them into year/month/day for display. `structureVersion` increments on
/// any months/weekDays edit so views and payloads can invalidate caches.
@Model
final class CalendarSystem {
    var id: UUID = UUID()
    var epochName: String = ""
    var startingYear: Int = 1
    var structureVersion: Int = 1

    var monthsData: Data?
    var weekDaysData: Data?
    var cyclesData: Data?

    /// The campaign's current date as an absolute epoch day.
    var currentEpochDay: Int?

    /// Whether players can see the current date.
    var isDateShared: Bool = false

    var campaign: Campaign?

    // MARK: Structure accessors

    var months: [CalendarMonth] {
        get { (monthsData.flatMap { try? JSONDecoder().decode([CalendarMonth].self, from: $0) }) ?? [] }
        set {
            monthsData = try? JSONEncoder().encode(newValue)
            structureVersion += 1
        }
    }

    var weekDays: [WeekDay] {
        get { (weekDaysData.flatMap { try? JSONDecoder().decode([WeekDay].self, from: $0) }) ?? [] }
        set {
            weekDaysData = try? JSONEncoder().encode(newValue)
            structureVersion += 1
        }
    }

    var cycles: [CalendarCycle] {
        get { (cyclesData.flatMap { try? JSONDecoder().decode([CalendarCycle].self, from: $0) }) ?? [] }
        set { cyclesData = try? JSONEncoder().encode(newValue) }
    }

    /// The conversion engine for this structure. Cheap to construct;
    /// views may cache keyed on structureVersion.
    var math: CalendarMath {
        CalendarMath(months: months, weekDays: weekDays, startingYear: startingYear)
    }

    func displayString(forEpochDay day: Int) -> String {
        math.displayString(forEpochDay: day, epochName: epochName)
    }

    func advanceCurrentDay(by delta: Int = 1) {
        currentEpochDay = (currentEpochDay ?? 0) + delta
    }

    init(epochName: String = "Year", startingYear: Int = 1) {
        self.id = UUID()
        self.epochName = epochName
        self.startingYear = startingYear
    }

    // MARK: Presets

    /// Gregorian starter (fixed 365 days, no leap years — declared, not a bug).
    /// currentEpochDay = 0 means day 1 of month 0 of startingYear: consistent,
    /// unlike the old preset whose currentDate predated its own epoch.
    static func gregorian(startingYear: Int = 2026) -> CalendarSystem {
        let cal = CalendarSystem(epochName: "AD", startingYear: startingYear)
        let monthDefs: [(String, Int)] = [
            ("January", 31), ("February", 28), ("March", 31), ("April", 30),
            ("May", 31), ("June", 30), ("July", 31), ("August", 31),
            ("September", 30), ("October", 31), ("November", 30), ("December", 31),
        ]
        cal.months = monthDefs.enumerated().map { CalendarMonth(name: $1.0, dayCount: $1.1, sortOrder: $0) }
        cal.weekDays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
            .enumerated().map { WeekDay(name: $1, sortOrder: $0) }
        cal.currentEpochDay = 0
        return cal
    }
}

// MARK: - Event Type

@Model
final class EventType {
    var id: UUID = UUID()
    var name: String = ""
    var iconName: String = "calendar"
    var colorHex: String = "#F59E0B"
    var sortOrder: Int = 0
    var isArchived: Bool = false

    /// Non-nil on seeded records; enables idempotent seeding and dedupe.
    var seedKey: String?

    var campaign: Campaign?

    @Relationship(deleteRule: .nullify, inverse: \CalendarEvent.eventType)
    var events: [CalendarEvent]?

    init(name: String, iconName: String = "calendar", colorHex: String = "#F59E0B", sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}

extension EventType: Archivable {}

// MARK: - Resolution Mechanic

@Model
final class ResolutionMechanic {
    var id: UUID = UUID()
    var name: String = ""
    var procedureDescription: String = ""
    var notes: String = ""
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var audienceData: Data?

    var campaign: Campaign?

    /// Tagged property definitions displayed live on the reference card.
    @Relationship(deleteRule: .nullify, inverse: \PropertyDefinition.taggedByMechanics)
    var taggedProperties: [PropertyDefinition]?

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    init(name: String, description: String = "", notes: String = "") {
        self.id = UUID()
        self.name = name
        self.procedureDescription = description
        self.notes = notes
    }
}

extension ResolutionMechanic: Archivable {}
