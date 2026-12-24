import SwiftUI
import SwiftData

// MARK: - GM Campaign View

/// The GM workspace shell. Regular width: sidebar + detail stack. Compact:
/// one stack. Both render destinations through the single
/// `destinationView(for:)` switch, so no screen exists twice.
struct GMCampaignView: View {
    let campaign: Campaign
    let onClose: () -> Void

    @State private var router = Router()
    @State private var showQuickSwitcher = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        adaptiveBody
            .environment(router)
            .sheet(isPresented: $showQuickSwitcher) {
                QuickSwitcherView(campaign: campaign) { destination in
                    router.jump(to: destination)
                    showQuickSwitcher = false
                }
            }
            #if os(macOS)
            .onKeyPress(keys: ["k"], phases: .down) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                showQuickSwitcher = true
                return .handled
            }
            #endif
    }

    @ViewBuilder
    private var adaptiveBody: some View {
        if sizeClass == .compact {
            compactBody
        } else {
            regularBody
        }
    }

    // MARK: Regular (sidebar + detail)

    private var regularBody: some View {
        NavigationSplitView {
            List(selection: rootSelection) {
                Section(campaign.name) {
                    sidebarRow(.dashboard)
                    sidebarRow(.calendar)
                    sidebarRow(.threads)
                    sidebarRow(.clocks)
                    sidebarRow(.handouts)
                }
                Section("Library") {
                    sidebarRow(.entities(typeID: nil))
                    ForEach(activeEntityTypes, id: \.id) { type in
                        Label(type.name, systemImage: type.iconName)
                            .tag(Destination.entities(typeID: type.id))
                    }
                    sidebarRow(.schema)
                    sidebarRow(.mechanics)
                }
                Section("Table") {
                    sidebarRow(.roster)
                    sidebarRow(.session)
                    sidebarRow(.shareHistory)
                    sidebarRow(.settings)
                }
            }
            .toolbar {
                ToolbarItem {
                    Button("Switch", systemImage: "magnifyingglass") { showQuickSwitcher = true }
                        .help("Quick Switcher (⌘K)")
                }
                ToolbarItem {
                    Button("Close Campaign", systemImage: "xmark.circle", action: onClose)
                }
            }
        } detail: {
            NavigationStack(path: pathBinding) {
                destinationView(for: router.root)
                    .navigationDestination(for: Destination.self) { destinationView(for: $0) }
            }
        }
    }

    private var rootSelection: Binding<Destination?> {
        Binding(
            get: { router.root },
            set: { if let it = $0 { router.setRoot(it) } }
        )
    }

    private func sidebarRow(_ destination: Destination) -> some View {
        Label(destination.label, systemImage: destination.systemImage)
            .tag(destination)
    }

    // MARK: Compact (single stack)

    private var compactBody: some View {
        NavigationStack(path: pathBinding) {
            List {
                Section {
                    ForEach(Destination.sidebarItems(for: campaign)) { destination in
                        Button {
                            router.navigate(to: destination)
                        } label: {
                            Label(destination.label, systemImage: destination.systemImage)
                        }
                    }
                }
            }
            .navigationTitle(campaign.name)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Switch", systemImage: "magnifyingglass") { showQuickSwitcher = true }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Campaigns", action: onClose)
                }
            }
            .navigationDestination(for: Destination.self) { destinationView(for: $0) }
        }
    }

    private var pathBinding: Binding<[Destination]> {
        Binding(get: { router.path }, set: { router.path = $0 })
    }

    // MARK: The single render point

    @ViewBuilder
    private func destinationView(for destination: Destination) -> some View {
        switch destination {
        case .dashboard:
            DashboardView(campaign: campaign)
        case .entities(let typeID):
            EntityListView(campaign: campaign,
                           entityType: activeEntityTypes.first { $0.id == typeID })
        case .entity(let id):
            if let entity = campaign.allEntityInstances.first(where: { $0.id == id }) {
                EntityDetailView(entity: entity, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This entity no longer exists.")
            }
        case .threads:
            ThreadListView(campaign: campaign)
        case .thread(let id):
            if let thread = campaign.allThreads.first(where: { $0.id == id }) {
                ThreadDetailView(thread: thread, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This thread no longer exists.")
            }
        case .calendar:
            CalendarView(campaign: campaign)
        case .event(let id):
            if let event = campaign.allEvents.first(where: { $0.id == id }) {
                EventDetailView(event: event, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This event no longer exists.")
            }
        case .clocks:
            ClockListView(campaign: campaign)
        case .schema:
            SchemaView(campaign: campaign)
        case .traitGroup(let id):
            if let group = campaign.allTraitGroups.first(where: { $0.id == id }) {
                TraitGroupEditorView(group: group, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This trait group no longer exists.")
            }
        case .entityType(let id):
            if let type = campaign.allEntityTypes.first(where: { $0.id == id }) {
                EntityTypeEditorView(entityType: type, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This entity type no longer exists.")
            }
        case .mechanics:
            MechanicsView(campaign: campaign)
        case .handouts:
            HandoutListView(campaign: campaign)
        case .handout(let id):
            if let handout = campaign.allHandouts.first(where: { $0.id == id }) {
                HandoutDetailView(handout: handout, campaign: campaign)
            } else {
                EmptyHint(icon: "questionmark.circle", title: "Not found",
                          message: "This handout no longer exists.")
            }
        case .roster:
            RosterView(campaign: campaign)
        case .session:
            HostSessionView(campaign: campaign)
        case .shareHistory:
            ShareHistoryView(campaign: campaign)
        case .settings:
            CampaignSettingsView(campaign: campaign, onClose: onClose)
        }
    }

    private var activeEntityTypes: [EntityType] {
        campaign.allEntityTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }
}

// MARK: - Quick Switcher

struct QuickSwitcherView: View {
    let campaign: Campaign
    let onSelect: (Destination) -> Void

    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    struct Match: Identifiable {
        let id = UUID()
        let label: String
        let sublabel: String
        let icon: String
        let destination: Destination
    }

    var body: some View {
        NavigationStack {
            List(matches) { match in
                Button {
                    onSelect(match.destination)
                } label: {
                    Label {
                        VStack(alignment: .leading) {
                            Text(match.label)
                            Text(match.sublabel).font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: match.icon)
                    }
                }
            }
            .searchable(text: $query, placement: .automatic, prompt: "Entities, threads, events, handouts…")
            .navigationTitle("Go to")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    private var matches: [Match] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }

        var results: [Match] = []
        for entity in campaign.allEntityInstances
        where !entity.isArchived && entity.name.localizedCaseInsensitiveContains(q) {
            results.append(Match(label: entity.name,
                                 sublabel: entity.entityType?.name ?? "Entity",
                                 icon: entity.entityType?.iconName ?? "person",
                                 destination: .entity(id: entity.id)))
        }
        for thread in campaign.allThreads
        where !thread.isArchived && thread.name.localizedCaseInsensitiveContains(q) {
            results.append(Match(label: thread.name, sublabel: "Thread",
                                 icon: "point.topleft.down.to.point.bottomright.curvepath",
                                 destination: .thread(id: thread.id)))
        }
        for event in campaign.allEvents
        where !event.isArchived && event.name.localizedCaseInsensitiveContains(q) {
            results.append(Match(label: event.name, sublabel: "Event", icon: "calendar",
                                 destination: .event(id: event.id)))
        }
        for handout in campaign.allHandouts
        where !handout.isArchived && handout.name.localizedCaseInsensitiveContains(q) {
            results.append(Match(label: handout.name, sublabel: "Handout", icon: "doc.text.image",
                                 destination: .handout(id: handout.id)))
        }
        return Array(results.prefix(30))
    }
}
