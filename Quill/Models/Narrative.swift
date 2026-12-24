import Foundation
import SwiftData

// MARK: - Story Thread

/// A storyline / mission / arc. Threads own their clocks, hold a cast of
/// entities, and accumulate references to the events that advanced them.
/// A thread with a cast and zero events is the normal state of GM prep.
@Model
final class StoryThread {
    var id: UUID = UUID()
    var name: String = ""
    /// Rich text with [[entity:UUID|alias]] link tokens.
    var threadDescription: String = ""
    var statusRaw: String = ThreadStatus.active.rawValue
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    var campaign: Campaign?

    /// Clocks owned by this thread; resolving/deleting the thread takes
    /// them with it. Standalone clocks have thread == nil.
    @Relationship(deleteRule: .cascade, inverse: \ProgressClock.thread)
    var clocks: [ProgressClock]?

    @Relationship(deleteRule: .cascade, inverse: \ThreadEntityLink.thread)
    var entityLinks: [ThreadEntityLink]?

    @Relationship(deleteRule: .cascade, inverse: \EventThreadLink.thread)
    var eventLinks: [EventThreadLink]?

    @Relationship(deleteRule: .cascade, inverse: \ImageAttachment.thread)
    var imageAttachments: [ImageAttachment]?

    @Relationship(deleteRule: .nullify, inverse: \Handout.thread)
    var handouts: [Handout]?

    // MARK: Computed

    var status: ThreadStatus {
        get { ThreadStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var activeClocks: [ProgressClock] {
        (clocks ?? []).filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    var cast: [EntityInstance] {
        (entityLinks ?? []).sorted { $0.sortOrder < $1.sortOrder }.compactMap(\.entity)
    }

    var linkedEvents: [CalendarEvent] {
        (eventLinks ?? []).compactMap(\.event)
    }

    func addCastMember(_ entity: EntityInstance, role: EntityRole = .cast) {
        guard !(entityLinks ?? []).contains(where: { $0.entity?.id == entity.id }) else { return }
        let nextOrder = ((entityLinks ?? []).map(\.sortOrder).max() ?? -1) + 1
        let link = ThreadEntityLink(thread: self, entity: entity, role: role, sortOrder: nextOrder)
        if entityLinks == nil { entityLinks = [] }
        entityLinks?.append(link)
    }

    func removeCastMember(_ entity: EntityInstance) {
        entityLinks?.removeAll { $0.entity?.id == entity.id }
    }

    func touch() { modifiedAt = Date() }

    init(name: String, description: String = "", audience: Audience = .gmOnly) {
        self.id = UUID()
        self.name = name
        self.threadDescription = description
        self.audienceData = audience.toData()
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension StoryThread: Archivable {}

// MARK: - Progress Clock

/// A Forged-in-the-Dark style progress tracker. Tick records are the
/// source of truth: current fill state is derived from them, each tick can
/// cite the event that caused it, and undo is "delete the last tick" — no
/// parallel state to keep in sync.
@Model
final class ProgressClock {
    var id: UUID = UUID()
    var name: String = ""
    var clockDescription: String = ""
    var totalSegments: Int = 4
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var audienceData: Data?

    var campaign: Campaign?

    /// Owning thread; nil for standalone campaign-level clocks.
    var thread: StoryThread?

    @Relationship(deleteRule: .cascade, inverse: \ClockTick.clock)
    var ticks: [ClockTick]?

    // MARK: Derived state

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var orderedTicks: [ClockTick] {
        (ticks ?? []).sorted { $0.sequence < $1.sequence }
    }

    var segmentFills: [SegmentFill] { orderedTicks.map(\.fill) }
    var filledCount: Int { ticks?.count ?? 0 }
    var successCount: Int { segmentFills.filter { $0 == .success }.count }
    var failureCount: Int { segmentFills.filter { $0 == .failure }.count }
    var isComplete: Bool { filledCount >= totalSegments }
    var progress: Double { Double(filledCount) / Double(max(totalSegments, 1)) }

    func fillType(at index: Int) -> SegmentFill? {
        let fills = segmentFills
        guard fills.indices.contains(index) else { return nil }
        return fills[index]
    }

    // MARK: Actions

    /// Fill the next segment, optionally citing the event that caused it.
    @discardableResult
    func tick(_ fill: SegmentFill, cause event: CalendarEvent? = nil) -> ClockTick? {
        guard !isComplete else { return nil }
        let nextSequence = (orderedTicks.last?.sequence ?? -1) + 1
        let tick = ClockTick(clock: self, fill: fill, sequence: nextSequence, event: event)
        if ticks == nil { ticks = [] }
        ticks?.append(tick)
        return tick
    }

    /// Remove the last tick — the clock's own back button.
    func undoLastTick() {
        guard let last = orderedTicks.last else { return }
        ticks?.removeAll { $0.id == last.id }
    }

    func reset() { ticks?.removeAll() }

    init(name: String, segments: Int = 4, description: String = "",
         thread: StoryThread? = nil, audience: Audience = .gmOnly) {
        self.id = UUID()
        self.name = name
        self.totalSegments = max(segments, 1)
        self.clockDescription = description
        self.thread = thread
        self.audienceData = audience.toData()
        self.createdAt = Date()
    }
}

extension ProgressClock: Archivable {}

// MARK: - Clock Tick

/// One filled segment: what kind, in what order, caused by which event.
/// The join record that makes clock history reconstructable and feeds the
/// player-side "what's new" feed.
@Model
final class ClockTick {
    var id: UUID = UUID()
    var sequence: Int = 0
    var fillRaw: String = SegmentFill.success.rawValue
    var createdAt: Date = Date()

    var clock: ProgressClock?

    @Relationship(deleteRule: .nullify, inverse: \CalendarEvent.clockTicks)
    var event: CalendarEvent?

    var fill: SegmentFill {
        get { SegmentFill(rawValue: fillRaw) ?? .success }
        set { fillRaw = newValue.rawValue }
    }

    init(clock: ProgressClock? = nil, fill: SegmentFill, sequence: Int, event: CalendarEvent? = nil) {
        self.id = UUID()
        self.clock = clock
        self.fillRaw = fill.rawValue
        self.sequence = sequence
        self.event = event
        self.createdAt = Date()
    }
}

// MARK: - Calendar Event

@Model
final class CalendarEvent {
    var id: UUID = UUID()
    var name: String = ""
    /// Rich text with [[entity:UUID|alias]] link tokens.
    var eventDescription: String = ""
    var sortOrder: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    /// Absolute epoch days. Nil startEpochDay = undated (inbox) event.
    var startEpochDay: Int?
    var endEpochDay: Int?

    var campaign: Campaign?
    var eventType: EventType?

    @Relationship(deleteRule: .cascade, inverse: \EventEntityLink.event)
    var entityLinks: [EventEntityLink]?

    @Relationship(deleteRule: .cascade, inverse: \EventThreadLink.event)
    var threadLinks: [EventThreadLink]?

    /// Ticks this event caused (inverse side; owned by their clocks).
    var clockTicks: [ClockTick]?

    @Relationship(deleteRule: .cascade, inverse: \ImageAttachment.event)
    var imageAttachments: [ImageAttachment]?

    @Relationship(deleteRule: .nullify, inverse: \Handout.event)
    var handouts: [Handout]?

    // MARK: Computed

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    var isDateRange: Bool { endEpochDay != nil }

    var linkedEntities: [EntityInstance] {
        (entityLinks ?? []).sorted { $0.sortOrder < $1.sortOrder }.compactMap(\.entity)
    }

    var linkedThreads: [StoryThread] {
        (threadLinks ?? []).compactMap(\.thread)
    }

    // MARK: Attachment management

    @discardableResult
    func linkEntity(_ entity: EntityInstance, role: EntityRole = .present) -> EventEntityLink {
        if let existing = (entityLinks ?? []).first(where: { $0.entity?.id == entity.id }) {
            existing.role = role
            return existing
        }
        let nextOrder = ((entityLinks ?? []).map(\.sortOrder).max() ?? -1) + 1
        let link = EventEntityLink(event: self, entity: entity, role: role, sortOrder: nextOrder)
        if entityLinks == nil { entityLinks = [] }
        entityLinks?.append(link)
        return link
    }

    func unlinkEntity(_ entity: EntityInstance) {
        entityLinks?.removeAll { $0.entity?.id == entity.id }
    }

    @discardableResult
    func linkThread(_ thread: StoryThread) -> EventThreadLink {
        if let existing = (threadLinks ?? []).first(where: { $0.thread?.id == thread.id }) {
            return existing
        }
        let link = EventThreadLink(event: self, thread: thread)
        if threadLinks == nil { threadLinks = [] }
        threadLinks?.append(link)
        return link
    }

    func unlinkThread(_ thread: StoryThread) {
        threadLinks?.removeAll { $0.thread?.id == thread.id }
    }

    func touch() { modifiedAt = Date() }

    init(name: String, startEpochDay: Int? = nil, eventType: EventType? = nil) {
        self.id = UUID()
        self.name = name
        self.startEpochDay = startEpochDay
        self.eventType = eventType
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension CalendarEvent: Archivable {}

// MARK: - Cross-Library Links

/// Entity appeared in an event, with what role. Inline [[entity:...]]
/// mentions in notes materialize as role == .mentioned.
@Model
final class EventEntityLink {
    var id: UUID = UUID()
    var roleRaw: String = EntityRole.present.rawValue
    var sortOrder: Int = 0

    var event: CalendarEvent?
    var entity: EntityInstance?

    var role: EntityRole {
        get { EntityRole(rawValue: roleRaw) ?? .present }
        set { roleRaw = newValue.rawValue }
    }

    init(event: CalendarEvent? = nil, entity: EntityInstance? = nil,
         role: EntityRole = .present, sortOrder: Int = 0) {
        self.id = UUID()
        self.event = event
        self.entity = entity
        self.roleRaw = role.rawValue
        self.sortOrder = sortOrder
    }
}

/// Entity belongs to a thread's cast.
@Model
final class ThreadEntityLink {
    var id: UUID = UUID()
    var roleRaw: String = EntityRole.cast.rawValue
    var sortOrder: Int = 0

    var thread: StoryThread?
    var entity: EntityInstance?

    var role: EntityRole {
        get { EntityRole(rawValue: roleRaw) ?? .cast }
        set { roleRaw = newValue.rawValue }
    }

    init(thread: StoryThread? = nil, entity: EntityInstance? = nil,
         role: EntityRole = .cast, sortOrder: Int = 0) {
        self.id = UUID()
        self.thread = thread
        self.entity = entity
        self.roleRaw = role.rawValue
        self.sortOrder = sortOrder
    }
}

/// Event advanced a thread. One event can advance several threads.
@Model
final class EventThreadLink {
    var id: UUID = UUID()
    var note: String = ""

    var event: CalendarEvent?
    var thread: StoryThread?

    init(event: CalendarEvent? = nil, thread: StoryThread? = nil, note: String = "") {
        self.id = UUID()
        self.event = event
        self.thread = thread
        self.note = note
    }
}
