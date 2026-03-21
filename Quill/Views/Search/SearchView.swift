import SwiftUI
import SwiftData

// MARK: - Search View

struct SearchView: View {
    let campaign: Campaign
    @Binding var searchText: String
    var onSelectEntity: ((EntityInstance) -> Void)?
    var onSelectEvent: ((CalendarEvent) -> Void)?
    var onSelectMechanic: ((ResolutionMechanic) -> Void)?

    var body: some View {
        List {
            if searchText.isEmpty {
                recentSection
            } else {
                let results = performSearch()

                if results.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    if !results.entities.isEmpty {
                        Section("Entities (\(results.entities.count))") {
                            ForEach(results.entities) { entity in
                                Button {
                                    onSelectEntity?(entity)
                                } label: {
                                    EntitySearchRow(entity: entity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !results.events.isEmpty {
                        Section("Events (\(results.events.count))") {
                            ForEach(results.events) { event in
                                Button {
                                    onSelectEvent?(event)
                                } label: {
                                    EventSearchRow(event: event, campaign: campaign)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if !results.mechanics.isEmpty {
                        Section("Mechanics (\(results.mechanics.count))") {
                            ForEach(results.mechanics) { mechanic in
                                Button {
                                    onSelectMechanic?(mechanic)
                                } label: {
                                    MechanicSearchRow(mechanic: mechanic)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Search")
    }

    // MARK: - Recent Section

    @ViewBuilder
    private var recentSection: some View {
        let recentEntities = campaign.allEntityInstances
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(8)

        if !recentEntities.isEmpty {
            Section("Recently Modified") {
                ForEach(Array(recentEntities)) { entity in
                    Button {
                        onSelectEntity?(entity)
                    } label: {
                        EntitySearchRow(entity: entity)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Search Logic

    private struct SearchResults {
        var entities: [EntityInstance] = []
        var events: [CalendarEvent] = []
        var mechanics: [ResolutionMechanic] = []

        var isEmpty: Bool {
            entities.isEmpty && events.isEmpty && mechanics.isEmpty
        }
    }

    private func performSearch() -> SearchResults {
        let query = searchText.lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return SearchResults() }

        var results = SearchResults()

        results.entities = campaign.allEntityInstances.filter { entity in
            if entity.name.localizedCaseInsensitiveContains(query) { return true }
            if entity.instanceDescription.localizedCaseInsensitiveContains(query) { return true }
            for value in entity.allPropertyValues {
                if let text = value.textValue, text.localizedCaseInsensitiveContains(query) { return true }
            }
            return false
        }
        .sorted {
            let aName = $0.name.localizedCaseInsensitiveContains(query)
            let bName = $1.name.localizedCaseInsensitiveContains(query)
            if aName != bName { return aName }
            if $0.isRetired != $1.isRetired { return !$0.isRetired }
            return $0.name < $1.name
        }

        results.events = campaign.allEvents.filter { event in
            event.name.localizedCaseInsensitiveContains(query) ||
            event.eventDescription.localizedCaseInsensitiveContains(query)
        }
        .sorted { $0.name < $1.name }

        results.mechanics = campaign.allMechanics.filter { mech in
            mech.name.localizedCaseInsensitiveContains(query) ||
            mech.procedureDescription.localizedCaseInsensitiveContains(query) ||
            mech.notes.localizedCaseInsensitiveContains(query)
        }
        .sorted { $0.name < $1.name }

        return results
    }
}

// MARK: - Search Result Rows

struct EntitySearchRow: View {
    let entity: EntityInstance

    var body: some View {
        HStack(spacing: 10) {
            if let entityType = entity.entityType {
                EntityTypeBadge(entityType, size: 28)
            } else {
                Image(systemName: "questionmark.circle")
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 28)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entity.name)
                        .font(.body.weight(.medium))
                    if entity.isRetired {
                        RetiredBadge()
                    }
                }
                HStack(spacing: 8) {
                    if let typeName = entity.entityType?.name {
                        Text(typeName)
                    }
                    if !entity.instanceDescription.isEmpty {
                        Text("—")
                        Text(entity.instanceDescription).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .opacity(entity.isRetired ? 0.6 : 1.0)
    }
}

struct EventSearchRow: View {
    let event: CalendarEvent
    let campaign: Campaign

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: event.resolvedEventType(in: campaign)?.iconName ?? "calendar")
                .foregroundStyle(Color(hex: event.resolvedEventType(in: campaign)?.colorHex ?? "#6B7280"))
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.name).font(.body.weight(.medium))
                HStack(spacing: 8) {
                    Text(event.category.displayName)
                    if let start = event.startDate {
                        Text("Day \(start.day), Month \(start.monthIndex + 1), Year \(start.year)")
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

struct MechanicSearchRow: View {
    let mechanic: ResolutionMechanic

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "book.closed")
                .foregroundStyle(.accent)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(mechanic.name).font(.body.weight(.medium))
                if !mechanic.procedureDescription.isEmpty {
                    Text(mechanic.procedureDescription)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Search Result Model

struct SearchResult: Identifiable {
    let id = UUID()
    enum Kind {
        case entity(EntityInstance)
        case event(CalendarEvent)
        case mechanic(ResolutionMechanic)
    }
    let kind: Kind
}
