import Foundation

/// Everything one player may read, as plain values.
///
/// This is the only place that decides what reaches a player. The page, the
/// saved file and the live updates are all built from it, so hidden items
/// leave no trace in any of them: no names, no setup text, no empty sections.
struct PlayerNotes {
    let campaignName: String
    let playerName: String
    /// The campaign's current date, when the GM shares it.
    let date: String?
    let groups: [Group]

    /// The entry shared with this player most recently.
    var latest: Entry? {
        groups.flatMap(\.entries).max { $0.sharedAt < $1.sharedAt }
    }

    struct Group {
        let title: String
        let entries: [Entry]
    }

    struct Entry {
        let id: UUID
        let kind: String
        let title: String
        var text: [Span] = []
        var detail: String?
        let sharedAt: Date
        var picture: Picture?
        var clock: Clock?
        var sections: [Section] = []
        var links: [LinkList] = []
    }

    /// A run of text, or the name of another entry the player can open.
    enum Span: Equatable {
        case text(String)
        case link(UUID, String)
    }

    struct Section {
        let title: String?
        let facts: [Fact]
    }

    struct Fact {
        let name: String
        let value: [Span]
    }

    struct LinkList {
        let title: String
        let links: [Span]
    }

    struct Clock {
        let segments: Int
        let fills: [SegmentFill]
    }

    struct Picture {
        let handoutID: UUID
        let width: Int
        let height: Int
        /// Changes with the picture, so browsers don't show an old copy.
        let version: Int
    }
}

// MARK: - Building

extension PlayerNotes {
    init(campaign: Campaign, player: Player) {
        self = Builder(campaign: campaign, player: player).notes()
    }

    /// The picture on a handout, if this player may see it.
    static func picture(handoutID: UUID, campaign: Campaign, player: Player) -> Data? {
        campaign.allHandouts
            .first { $0.id == handoutID && !$0.isArchived && $0.audience.includes(player: player.id) }?
            .imageData
    }
}

private struct Builder {
    let campaign: Campaign
    let player: Player
    let entities: [EntityInstance]
    let threads: [StoryThread]
    let events: [CalendarEvent]
    let handouts: [Handout]
    /// The name of each entry the player can open, by ID.
    let names: [UUID: String]
    /// When each item was last shared with this player.
    let sharedDates: [UUID: Date]

    init(campaign: Campaign, player: Player) {
        func visible<Item: Shareable & Archivable>(_ items: [Item]) -> [Item] {
            items.filter { !$0.isArchived && $0.audience.includes(player: player.id) }
        }
        self.campaign = campaign
        self.player = player
        entities = visible(campaign.allEntityInstances).filter { $0.entityType?.isArchived == false }
        threads = visible(campaign.allThreads)
        events = visible(campaign.allEvents)
        handouts = visible(campaign.allHandouts)

        let items: [any Shareable] = entities + threads + events + handouts
        names = Dictionary(items.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })

        var dates: [UUID: Date] = [:]
        for record in campaign.shareRecords ?? []
        where !record.isTakenBack && record.audience.includes(player: player.id) {
            dates[record.itemID] = max(record.date, dates[record.itemID] ?? .distantPast)
        }
        sharedDates = dates
    }

    func notes() -> PlayerNotes {
        let calendar = campaign.calendarSystem
        return PlayerNotes(
            campaignName: campaign.name,
            playerName: player.name,
            date: calendar.flatMap { calendar in
                calendar.isDateShared ? calendar.currentEpochDay.map(calendar.displayString) : nil
            },
            groups: ([clockGroup, handoutGroup] + entityGroups + [threadGroup, eventGroup, rulesGroup])
                .filter { !$0.entries.isEmpty }
        )
    }

    // MARK: Groups

    private var clockGroup: PlayerNotes.Group {
        let clocks = campaign.allClocks
            .filter { !$0.isArchived && $0.audience.includes(player: player.id) }
            .sorted { $0.sortOrder < $1.sortOrder }
        return .init(title: "Clocks", entries: clocks.map { clock in
            // A clock can be shared while its thread stays hidden, so the
            // thread is named only if the player can see it.
            .init(id: clock.id, kind: "Clock", title: clock.name, text: spans(clock.clockDescription),
                  sharedAt: sharedAt(clock.id),
                  clock: .init(segments: clock.totalSegments, fills: clock.segmentFills),
                  links: lists(("Part of", [clock.thread?.id])))
        })
    }

    private var handoutGroup: PlayerNotes.Group {
        let entries = handouts.map { handout in
            PlayerNotes.Entry(
                id: handout.id, kind: "Handout", title: handout.name, text: spans(handout.text),
                sharedAt: sharedAt(handout.id), picture: picture(of: handout),
                links: lists(("About", [handout.entity?.id, handout.thread?.id, handout.event?.id]))
            )
        }
        return .init(title: "Handouts", entries: entries.sorted { $0.sharedAt > $1.sharedAt })
    }

    private var entityGroups: [PlayerNotes.Group] {
        campaign.allEntityTypes.sorted { $0.sortOrder < $1.sortOrder }.map { type in
            let members = entities.filter { $0.entityType?.id == type.id }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            return .init(title: type.name, entries: members.map { entity in
                .init(id: entity.id, kind: type.name, title: entity.name, text: spans(entity.instanceDescription),
                      detail: entity.isRetired ? "Retired" : nil,
                      sharedAt: sharedAt(entity.id), sections: sections(of: entity, type: type),
                      links: lists(("Handouts", (entity.handouts ?? []).map(\.id)),
                                   ("Appears in", entity.linkedThreads.map(\.id) + entity.linkedEvents.map(\.id))))
            })
        }
    }

    private var threadGroup: PlayerNotes.Group {
        let ordered = threads.sorted { ($0.status != .active ? 1 : 0, $0.name) < ($1.status != .active ? 1 : 0, $1.name) }
        return .init(title: "Threads", entries: ordered.map { thread in
            .init(id: thread.id, kind: "Thread", title: thread.name, text: spans(thread.threadDescription),
                  detail: thread.status.displayName, sharedAt: sharedAt(thread.id),
                  links: lists(("Involves", thread.cast.map(\.id)),
                               ("Handouts", (thread.handouts ?? []).map(\.id)),
                               ("Events", thread.linkedEvents.map(\.id))))
        })
    }

    private var eventGroup: PlayerNotes.Group {
        let ordered = events.sorted { ($0.startEpochDay ?? .max, $0.sortOrder) < ($1.startEpochDay ?? .max, $1.sortOrder) }
        return .init(title: "Events", entries: ordered.map { event in
            .init(id: event.id, kind: event.eventType?.name ?? "Event", title: event.name,
                  text: spans(event.eventDescription), detail: dates(of: event), sharedAt: sharedAt(event.id),
                  links: lists(("Involves", event.linkedEntities.map(\.id)),
                               ("Handouts", (event.handouts ?? []).map(\.id)),
                               ("Threads", event.linkedThreads.map(\.id))))
        })
    }

    private var rulesGroup: PlayerNotes.Group {
        let mechanics = campaign.allMechanics
            .filter { !$0.isArchived && $0.audience.includes(player: player.id) }
            .sorted { $0.sortOrder < $1.sortOrder }
        return .init(title: "Rules", entries: mechanics.map { mechanic in
            let notes = PlayerNotes.Fact(name: "Notes", value: spans(mechanic.notes))
            return .init(id: mechanic.id, kind: "Rule", title: mechanic.name, text: spans(mechanic.procedureDescription),
                         sharedAt: sharedAt(mechanic.id),
                         sections: notes.value.isEmpty ? [] : [.init(title: nil, facts: [notes])])
        })
    }

    // MARK: Pieces

    /// Items without a history line became visible when the player joined.
    private func sharedAt(_ id: UUID) -> Date { sharedDates[id] ?? player.createdAt }

    private func link(_ id: UUID?) -> PlayerNotes.Span? {
        id.flatMap { id in names[id].map { .link(id, $0) } }
    }

    private func lists(_ lists: (title: String, ids: [UUID?])...) -> [PlayerNotes.LinkList] {
        lists.compactMap { title, ids in
            let links = ids.compactMap(link)
            return links.isEmpty ? nil : .init(title: title, links: links)
        }
    }

    /// Links to hidden entities lose their alias too, since it may give the
    /// entity away.
    private func spans(_ source: String) -> [PlayerNotes.Span] {
        guard !source.isEmpty else { return [] }
        return RichTextLinks.parse(source).map { segment in
            switch segment {
            case .text(let text): .text(text)
            case .entityLink(let id, let alias): names[id].map { .link(id, alias ?? $0) } ?? .text("(unknown)")
            }
        }
    }

    private func dates(of event: CalendarEvent) -> String? {
        guard let calendar = campaign.calendarSystem, let start = event.startEpochDay else { return nil }
        let first = calendar.displayString(forEpochDay: start)
        guard let end = event.endEpochDay, end > start else { return first }
        return "\(first) to \(calendar.displayString(forEpochDay: end))"
    }

    private func picture(of handout: Handout) -> PlayerNotes.Picture? {
        guard handout.hasImage else { return nil }
        return .init(handoutID: handout.id, width: handout.imageWidth, height: handout.imageHeight,
                     version: Int(handout.modifiedAt.timeIntervalSince1970))
    }

    private func sections(of entity: EntityInstance, type: EntityType) -> [PlayerNotes.Section] {
        let shared = type.orderedTraitGroups
            .filter { entity.sectionAudience(for: $0).includes(player: player.id) }
            .map { PlayerNotes.Section(title: $0.name, facts: facts($0.sortedProperties, on: entity)) }
        let loose = PlayerNotes.Section(title: nil, facts: facts(type.sortedInlineProperties, on: entity))
        return ([loose] + shared).filter { !$0.facts.isEmpty }
    }

    /// Empty values are left out, and so is a link to something hidden, so
    /// the two can't be told apart.
    private func facts(_ definitions: [PropertyDefinition], on entity: EntityInstance) -> [PlayerNotes.Fact] {
        definitions.filter { $0.audience.includes(player: player.id) }.compactMap { definition in
            let value = value(of: definition, on: entity)
            return value.isEmpty ? nil : .init(name: definition.name, value: value)
        }
    }

    private func value(of definition: PropertyDefinition, on entity: EntityInstance) -> [PlayerNotes.Span] {
        if definition.propertyType == .computed {
            guard let formula = definition.formula,
                  case .success = FormulaEvaluator.evaluate(formula: formula, entity: entity) else { return [] }
            return [.text(FormulaEvaluator.displayString(formula: formula, entity: entity))]
        }
        guard let value = entity.value(for: definition), value.hasValue else { return [] }
        switch definition.propertyType {
        case .text: return spans(value.textValue ?? "")
        case .reference: return [link(value.referencedEntity?.id)].compactMap { $0 }
        case .multiReference: return value.referencedEntities.compactMap { link($0.id) }
        default: return [.text(value.displayString)]
        }
    }
}
