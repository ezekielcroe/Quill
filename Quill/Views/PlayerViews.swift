import SwiftUI
import SwiftData

// MARK: - Player Campaign View

/// The read-only workspace for a received campaign. Everything shown here
/// already passed the GM-side serializer filter; there is no visibility
/// logic in this layer, only display. The old app never routed players
/// here — RootView always opened the GM ContentView.
struct PlayerCampaignView: View {
    let campaign: Campaign
    let onClose: () -> Void

    @Environment(SessionCoordinator.self) private var session
    @State private var selection: Tab = .overview

    enum Tab: String, CaseIterable, Identifiable {
        case overview = "Overview"
        case entities = "Entities"
        case threads = "Threads"
        case timeline = "Timeline"
        var id: String { rawValue }

        var icon: String {
            switch self {
            case .overview: "square.grid.2x2"
            case .entities: "person.text.rectangle"
            case .threads: "point.topleft.down.to.point.bottomright.curvepath"
            case .timeline: "calendar.day.timeline.left"
            }
        }
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(Tab.allCases) { tab in
                    tabContent(tab)
                        .tabItem { Label(tab.rawValue, systemImage: tab.icon) }
                        .tag(tab)
                }
            }
            .navigationTitle(campaign.name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Campaigns", action: onClose)
                }
                ToolbarItem(placement: .primaryAction) {
                    connectionBadge
                }
            }
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: Tab) -> some View {
        switch tab {
        case .overview: PlayerOverviewView(campaign: campaign)
        case .entities: PlayerEntityListView(campaign: campaign)
        case .threads: PlayerThreadListView(campaign: campaign)
        case .timeline: PlayerTimelineView(campaign: campaign)
        }
    }

    private var connectionBadge: some View {
        Group {
            switch session.state {
            case .connected:
                Label("Live", systemImage: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(.green)
            default:
                Label("Offline copy", systemImage: "icloud.slash")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
    }
}

// MARK: - Overview

struct PlayerOverviewView: View {
    let campaign: Campaign
    @Environment(SessionCoordinator.self) private var session

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                whatsNewCard
                dateCard
                clocksCard
            }
            .padding()
        }
    }

    @ViewBuilder
    private var whatsNewCard: some View {
        if let changes = session.lastReceiveResult?.changes, changes.hasChanges {
            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Since the last update", systemImage: "sparkles")
                        .font(.headline)
                    ForEach(newEntities, id: \.id) { entity in
                        Label("New: \(entity.name)", systemImage: "plus.circle")
                            .font(.callout)
                    }
                    ForEach(updatedEntities, id: \.id) { entity in
                        Label("Updated: \(entity.name)", systemImage: "arrow.triangle.2.circlepath")
                            .font(.callout)
                    }
                    ForEach(newEvents, id: \.id) { event in
                        Label("Event: \(event.name)", systemImage: "calendar.badge.plus")
                            .font(.callout)
                    }
                }
            }
        }
    }

    private var dateCard: some View {
        GroupBox("Current Date") {
            if let cal = campaign.calendarSystem, let day = cal.currentEpochDay {
                VStack(alignment: .leading) {
                    Text(cal.displayString(forEpochDay: day)).font(.title3.bold())
                    if let weekday = cal.math.weekdayName(forEpochDay: day) {
                        Text(weekday).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("No date shared").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var clocksCard: some View {
        let clocks = campaign.allClocks.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
        if !clocks.isEmpty {
            GroupBox("Clocks") {
                ForEach(clocks, id: \.id) { clock in
                    HStack(spacing: 12) {
                        ClockFace(clock: clock, size: 44)
                        VStack(alignment: .leading) {
                            Text(clock.name)
                            HStack {
                                Text("\(clock.filledCount)/\(clock.totalSegments)")
                                    .font(.caption).foregroundStyle(.secondary)
                                if let thread = clock.thread {
                                    Text("· \(thread.name)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private var newEntities: [EntityInstance] {
        guard let ids = session.lastReceiveResult?.changes.newEntityIDs else { return [] }
        return campaign.allEntityInstances.filter { ids.contains($0.id) }
    }

    private var updatedEntities: [EntityInstance] {
        guard let ids = session.lastReceiveResult?.changes.updatedEntityIDs else { return [] }
        return campaign.allEntityInstances.filter { ids.contains($0.id) }
    }

    private var newEvents: [CalendarEvent] {
        guard let ids = session.lastReceiveResult?.changes.newEventIDs else { return [] }
        return campaign.allEvents.filter { ids.contains($0.id) }
    }
}

// MARK: - Entities

struct PlayerEntityListView: View {
    let campaign: Campaign
    @State private var searchText = ""

    var body: some View {
        List {
            ForEach(types, id: \.id) { type in
                let entities = instances(of: type)
                if !entities.isEmpty {
                    Section(type.name) {
                        ForEach(entities, id: \.id) { entity in
                            NavigationLink {
                                PlayerEntityDetailView(entity: entity, campaign: campaign)
                            } label: {
                                Text(entity.name).strikethrough(entity.isRetired)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText)
    }

    private var types: [EntityType] {
        campaign.allEntityTypes.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func instances(of type: EntityType) -> [EntityInstance] {
        type.allInstances
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
    }
}

struct PlayerEntityDetailView: View {
    let entity: EntityInstance
    let campaign: Campaign

    var body: some View {
        Form {
            if !entity.instanceDescription.isEmpty {
                Section {
                    Text(entity.instanceDescription)
                }
            }
            ForEach(entity.entityType?.orderedTraitGroups ?? [], id: \.id) { group in
                let rows = valueRows(in: group)
                if !rows.isEmpty {
                    Section(group.name) {
                        ForEach(rows, id: \.0.id) { definition, display in
                            LabeledContent(definition.name, value: display)
                        }
                    }
                }
            }
            inlineSection
        }
        .formStyle(.grouped)
        .navigationTitle(entity.name)
    }

    /// Only definitions with a delivered value render. The payload already
    /// filtered by audience; an empty group simply doesn't appear.
    private func valueRows(in group: TraitGroup) -> [(PropertyDefinition, String)] {
        group.sortedProperties.compactMap { def in
            guard let value = entity.value(for: def) else { return nil }
            let display = def.propertyType == .computed
                ? value.numberValue.map { $0 == $0.rounded(.down) ? String(Int($0)) : String(format: "%.1f", $0) } ?? "—"
                : value.displayString
            return (def, display)
        }
    }

    @ViewBuilder
    private var inlineSection: some View {
        let rows = (entity.entityType?.sortedInlineProperties ?? []).compactMap { def -> (PropertyDefinition, String)? in
            guard let value = entity.value(for: def) else { return nil }
            return (def, value.displayString)
        }
        if !rows.isEmpty {
            Section("Details") {
                ForEach(rows, id: \.0.id) { definition, display in
                    LabeledContent(definition.name, value: display)
                }
            }
        }
    }
}

// MARK: - Threads

struct PlayerThreadListView: View {
    let campaign: Campaign

    var body: some View {
        List {
            ForEach(ThreadStatus.allCases) { status in
                let threads = threads(with: status)
                if !threads.isEmpty {
                    Section(status.displayName) {
                        ForEach(threads, id: \.id) { thread in
                            NavigationLink {
                                PlayerThreadDetailView(thread: thread, campaign: campaign)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(thread.name)
                                    if !thread.cast.isEmpty {
                                        Text(thread.cast.map(\.name).joined(separator: ", "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if campaign.allThreads.isEmpty {
                EmptyHint(icon: "point.topleft.down.to.point.bottomright.curvepath",
                          title: "No threads shared",
                          message: "The GM hasn't revealed any storylines yet.")
            }
        }
    }

    private func threads(with status: ThreadStatus) -> [StoryThread] {
        campaign.allThreads.filter { $0.status == status }.sorted { $0.modifiedAt > $1.modifiedAt }
    }
}

struct PlayerThreadDetailView: View {
    let thread: StoryThread
    let campaign: Campaign

    var body: some View {
        Form {
            if !thread.threadDescription.isEmpty {
                Section { Text(thread.threadDescription) }
            }
            if !thread.cast.isEmpty {
                Section("Cast") {
                    ForEach(thread.cast, id: \.id) { member in
                        NavigationLink(member.name) {
                            PlayerEntityDetailView(entity: member, campaign: campaign)
                        }
                    }
                }
            }
            let clocks = thread.activeClocks
            if !clocks.isEmpty {
                Section("Clocks") {
                    ForEach(clocks, id: \.id) { clock in
                        HStack(spacing: 12) {
                            ClockFace(clock: clock, size: 44)
                            Text(clock.name)
                            Spacer()
                            Text("\(clock.filledCount)/\(clock.totalSegments)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            let events = thread.linkedEvents.sorted { ($0.startEpochDay ?? .max) < ($1.startEpochDay ?? .max) }
            if !events.isEmpty {
                Section("Advanced By") {
                    ForEach(events, id: \.id) { event in
                        NavigationLink(event.name) {
                            PlayerEventDetailView(event: event, campaign: campaign)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(thread.name)
    }
}

// MARK: - Timeline

struct PlayerTimelineView: View {
    let campaign: Campaign

    var body: some View {
        List {
            ForEach(datedEvents, id: \.id) { event in
                NavigationLink {
                    PlayerEventDetailView(event: event, campaign: campaign)
                } label: {
                    HStack {
                        if let type = event.eventType {
                            Image(systemName: type.iconName)
                                .foregroundStyle(Color(hex: type.colorHex))
                        }
                        VStack(alignment: .leading) {
                            Text(event.name)
                            if let day = event.startEpochDay, let cal = campaign.calendarSystem {
                                Text(cal.displayString(forEpochDay: day))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if datedEvents.isEmpty {
                EmptyHint(icon: "calendar", title: "No events shared",
                          message: "Events appear here as the GM reveals them.")
            }
        }
    }

    private var datedEvents: [CalendarEvent] {
        campaign.allEvents.sorted {
            ($0.startEpochDay ?? .max, $0.sortOrder) < ($1.startEpochDay ?? .max, $1.sortOrder)
        }
    }
}

struct PlayerEventDetailView: View {
    let event: CalendarEvent
    let campaign: Campaign

    var body: some View {
        Form {
            Section {
                if let day = event.startEpochDay, let cal = campaign.calendarSystem {
                    LabeledContent("Date") {
                        Text(cal.displayString(forEpochDay: day))
                    }
                    if let end = event.endEpochDay {
                        LabeledContent("Through") {
                            Text(cal.displayString(forEpochDay: end))
                        }
                    }
                }
                if let type = event.eventType {
                    LabeledContent("Type", value: type.name)
                }
            }
            if !event.eventDescription.isEmpty {
                Section { Text(event.eventDescription) }
            }
            let entities = event.linkedEntities
            if !entities.isEmpty {
                Section("Who was there") {
                    ForEach(entities, id: \.id) { entity in
                        NavigationLink(entity.name) {
                            PlayerEntityDetailView(entity: entity, campaign: campaign)
                        }
                    }
                }
            }
            let threads = event.linkedThreads
            if !threads.isEmpty {
                Section("Threads") {
                    ForEach(threads, id: \.id) { thread in
                        NavigationLink(thread.name) {
                            PlayerThreadDetailView(thread: thread, campaign: campaign)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(event.name)
    }
}
