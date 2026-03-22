import SwiftUI
import SwiftData

// MARK: - Content View (Adaptive Layout)

/// The main campaign workspace. Uses NavigationSplitView at regular width
/// and collapses gracefully to a NavigationStack at compact width.
/// Integrates QuickSwitcher (⌘K) and P2P status bar as overlays.
struct ContentView: View {
    @Bindable var campaign: Campaign
    var onClose: () -> Void

    // Navigation state — centralized in router for cross-view navigation
    @State private var router = NavigationRouter()

    // P2P session state — lives here so it persists across navigation
    @State private var sessionManager = P2PSessionManager()

    // Layout
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ZStack {
            // Main layout — adaptive based on size class
            if sizeClass == .compact {
                compactLayout
            } else {
                regularLayout
            }

            // Quick Switcher overlay
            if router.showingQuickSwitcher {
                QuickSwitcherView(
                    campaign: campaign,
                    router: router,
                    isPresented: $router.showingQuickSwitcher
                )
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .zIndex(100)
            }
        }
        .animation(.easeOut(duration: 0.15), value: router.showingQuickSwitcher)
        #if os(macOS)
        // Single hidden button for ⌘K — the toolbar button is display-only
        .background {
            Button("") {
                router.showingQuickSwitcher = true
            }
            .keyboardShortcut("k", modifiers: .command)
            .hidden()
        }
        #endif
    }

    // MARK: - Regular Layout (Three-Column Split View)

    private var regularLayout: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } content: {
            VStack(spacing: 0) {
                // P2P status bar (when hosting)
                if isHostingP2P {
                    P2PStatusBar(campaign: campaign, sessionManager: sessionManager)
                }
                contentColumn
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 360, max: 520)
        } detail: {
            detailColumn
        }
        .navigationSplitViewStyle(.balanced)
        .searchable(
            text: $router.searchText,
            placement: .sidebar,
            prompt: "Search entities, events..."
        )
        .onSubmit(of: .search) {
            router.showingSearch = true
            router.selectedDestination = nil
        }
    }

    // MARK: - Compact Layout (Single-Column Stack)

    private var compactLayout: some View {
        NavigationStack(path: $router.compactPath) {
            compactSidebarRoot
                .navigationDestination(for: CompactDestination.self) { dest in
                    compactDestinationView(dest)
                }
        }
        .overlay(alignment: .bottomTrailing) {
            // Quick Switcher FAB on iOS
            if !router.showingQuickSwitcher {
                QuickSwitcherButton(isPresented: $router.showingQuickSwitcher)
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
            }
        }
    }

    // MARK: - Compact Sidebar Root

    private var compactSidebarRoot: some View {
        List {
            // P2P bar at top when hosting
            if isHostingP2P {
                Section {
                    P2PStatusBar(campaign: campaign, sessionManager: sessionManager)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
            }

            // Current date
            if let cal = campaign.calendarSystem, let current = cal.currentDate {
                Section {
                    CurrentDateRow(calendarSystem: cal, currentDate: current)
                }
            }

            // Quick Switcher shortcut
            Section {
                Button {
                    router.showingQuickSwitcher = true
                } label: {
                    Label("Quick Search", systemImage: "magnifyingglass")
                        .foregroundStyle(.accent)
                }
            }

            // My World
            Section("My World") {
                ForEach(sortedEntityTypes) { entityType in
                    NavigationLink(value: CompactDestination.entityList(entityType.id)) {
                        Label {
                            Text(entityType.name)
                        } icon: {
                            Image(systemName: entityType.iconName)
                                .foregroundStyle(Color(hex: entityType.colorHex))
                        }
                        .badge(entityType.allInstances.filter { !$0.isRetired }.count)
                    }
                }
                if !campaign.isReadOnly {
                    Button { router.showingNewEntityType = true } label: {
                        Label("New Entity Type", systemImage: "plus").foregroundStyle(.accent)
                    }
                }
            }

            // Campaign
            Section("Campaign") {
                NavigationLink(value: CompactDestination.calendar) {
                    Label("Calendar", systemImage: "calendar")
                        .badge(campaign.allEvents.count)
                }
                NavigationLink(value: CompactDestination.clocks) {
                    Label("Clocks", systemImage: "clock.fill")
                        .badge(campaign.allClocks.filter { !$0.isComplete }.count)
                }
            }

            // Reference
            Section("Reference") {
                NavigationLink(value: CompactDestination.mechanics) {
                    Label("Mechanics", systemImage: "book.closed")
                        .badge(campaign.allMechanics.count)
                }
                if !campaign.isReadOnly {
                    NavigationLink(value: CompactDestination.schema) {
                        Label("Trait Groups", systemImage: "square.stack.3d.up")
                            .badge(campaign.allTraitGroups.count)
                    }
                }
            }

            // Tools
            if !campaign.isReadOnly {
                Section {
                    NavigationLink(value: CompactDestination.sharing) {
                        Label("Share", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    NavigationLink(value: CompactDestination.export) {
                        Label("Export", systemImage: "square.and.arrow.up")
                    }
                }
            }

            Section {
                NavigationLink(value: CompactDestination.help) {
                    Label("Help", systemImage: "questionmark.circle")
                }
                NavigationLink(value: CompactDestination.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .navigationTitle(campaign.name)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { onClose() } label: {
                    Label("All Campaigns", systemImage: "chevron.left")
                }
            }
        }
        .sheet(isPresented: $router.showingNewEntityType) {
            NewEntityTypeView(campaign: campaign)
                .quillSheet()
        }
    }

    // MARK: - Compact Destination Router

    @ViewBuilder
    private func compactDestinationView(_ dest: CompactDestination) -> some View {
        switch dest {
        case .entityList(let typeID):
            if let entityType = campaign.allEntityTypes.first(where: { $0.id == typeID }) {
                CompactEntityListView(
                    campaign: campaign,
                    entityType: entityType,
                    router: router
                )
            }
        case .entityDetail(let entityID):
            if let entity = campaign.allEntityInstances.first(where: { $0.id == entityID }) {
                EntityDetailView(
                    entity: entity,
                    campaign: campaign,
                    onNavigateToEntity: { target in
                        router.compactPath.append(.entityDetail(target.id))
                    },
                    onNavigateToDay: { day in
                        router.compactPath.append(.calendarDay(day))
                    }
                )
            }
        case .calendar:
            CalendarView(campaign: campaign, selectedDay: $router.selectedDay)
        case .calendarDay(let day):
            if let cal = campaign.calendarSystem {
                CompactCalendarDayView(campaign: campaign, calendarSystem: cal, day: day)
            }
        case .clocks:
            ClockListView(campaign: campaign)
        case .mechanics:
            MechanicListView(campaign: campaign, selectedMechanicID: $router.selectedMechanicID)
        case .mechanicDetail(let id):
            if let mech = campaign.allMechanics.first(where: { $0.id == id }) {
                MechanicReferenceCard(mechanic: mech, campaign: campaign, entity: nil)
            }
        case .schema:
            TraitGroupListView(campaign: campaign, selectedTraitGroupID: $router.selectedTraitGroupID)
        case .traitGroupDetail(let id):
            if let group = campaign.allTraitGroups.first(where: { $0.id == id }) {
                TraitGroupDetailView(traitGroup: group, campaign: campaign)
            }
        case .sharing:
            P2PHostView(campaign: campaign)
        case .export:
            ExportCampaignView(campaign: campaign)
        case .help:
            HelpGlossaryView()
        case .settings:
            CampaignSettingsView(campaign: campaign)
        }
    }

    // MARK: - Sidebar (Regular Width)

    private var sidebar: some View {
        List(selection: $router.selectedDestination) {
            if let cal = campaign.calendarSystem, let current = cal.currentDate {
                Section {
                    CurrentDateRow(calendarSystem: cal, currentDate: current)
                }
            }

            Section("My World") {
                ForEach(sortedEntityTypes) { entityType in
                    Label {
                        Text(entityType.name)
                    } icon: {
                        Image(systemName: entityType.iconName)
                            .foregroundStyle(Color(hex: entityType.colorHex))
                    }
                    .badge(entityType.allInstances.filter { !$0.isRetired }.count)
                    .tag(SidebarDestination.entityType(entityType.id))
                }
                .onDelete { offsets in
                    if !campaign.isReadOnly { deleteEntityTypes(at: offsets) }
                }
                if !campaign.isReadOnly {
                    Button { router.showingNewEntityType = true } label: {
                        Label("New Entity Type", systemImage: "plus").foregroundStyle(.accent)
                    }
                }
            }

            Section("Campaign") {
                Label("Calendar", systemImage: "calendar")
                    .badge(campaign.allEvents.count)
                    .tag(SidebarDestination.calendar)
                Label("Clocks", systemImage: "clock.fill")
                    .badge(campaign.allClocks.filter { !$0.isComplete }.count)
                    .tag(SidebarDestination.clocks)
            }

            Section("Reference") {
                Label("Mechanics", systemImage: "book.closed")
                    .badge(campaign.allMechanics.count)
                    .tag(SidebarDestination.mechanics)
                if !campaign.isReadOnly {
                    Label("Trait Groups", systemImage: "square.stack.3d.up")
                        .badge(campaign.allTraitGroups.count)
                        .tag(SidebarDestination.schema)
                }
            }

            if !campaign.isReadOnly {
                Section {
                    // When hosting, the P2PStatusBar handles push controls —
                    // only show "Start Sharing" when idle
                    if !isHostingP2P {
                        Button {
                            sessionManager.startHosting(campaign: campaign, modelContext: modelContext)
                        } label: {
                            Label("Start Sharing", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    Label("Export", systemImage: "square.and.arrow.up")
                        .tag(SidebarDestination.export)
                }
            }

            Section {
                Label("Help", systemImage: "questionmark.circle")
                    .tag(SidebarDestination.help)
                Label("Settings", systemImage: "gearshape")
                    .tag(SidebarDestination.settings)
            }
        }
        .navigationTitle(campaign.name)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button { onClose() } label: {
                    Label("All Campaigns", systemImage: "chevron.left")
                }
            }
            #if os(macOS)
            ToolbarItem(placement: .primaryAction) {
                // Display-only — actual shortcut is on the hidden Button in body
                Button {
                    router.showingQuickSwitcher = true
                } label: {
                    Label("Quick Search (⌘K)", systemImage: "magnifyingglass")
                }
            }
            #endif
        }
        .sheet(isPresented: $router.showingNewEntityType) {
            NewEntityTypeView(campaign: campaign)
        }
    }

    // MARK: - Content Column (Regular Width)

    @ViewBuilder
    private var contentColumn: some View {
        if router.showingSearch {
            SearchView(
                campaign: campaign,
                searchText: $router.searchText,
                onSelectEntity: { entity in
                    router.searchSelectedEntity = entity
                    router.searchSelectedEvent = nil
                    router.searchSelectedMechanic = nil
                },
                onSelectEvent: { event in
                    router.searchSelectedEvent = event
                    router.searchSelectedEntity = nil
                    router.searchSelectedMechanic = nil
                },
                onSelectMechanic: { mechanic in
                    router.searchSelectedMechanic = mechanic
                    router.searchSelectedEntity = nil
                    router.searchSelectedEvent = nil
                }
            )
        } else if let dest = router.selectedDestination {
            switch dest {
            case .entityType(let typeID):
                if let entityType = campaign.allEntityTypes.first(where: { $0.id == typeID }) {
                    EntityListView(campaign: campaign, entityType: entityType, selectedEntityID: $router.selectedEntityID)
                } else {
                    QuillEmptyState(icon: "questionmark.folder", title: "Not Found", message: "Entity type no longer exists.")
                }
            case .calendar:
                CalendarView(campaign: campaign, selectedDay: $router.selectedDay)
            case .clocks:
                ClockListView(campaign: campaign)
            case .mechanics:
                MechanicListView(campaign: campaign, selectedMechanicID: $router.selectedMechanicID)
            case .schema:
                TraitGroupListView(campaign: campaign, selectedTraitGroupID: $router.selectedTraitGroupID)
            case .sharing:
                P2PHostView(campaign: campaign)
            case .export:
                ExportCampaignView(campaign: campaign)
            case .help:
                HelpGlossaryView()
            case .settings:
                CampaignSettingsView(campaign: campaign)
            case .search:
                SearchView(campaign: campaign, searchText: $router.searchText)
            }
        } else {
            CampaignDashboardView(
                campaign: campaign,
                onNavigate: { router.selectedDestination = $0 },
                onSelectEntity: { router.selectedEntityID = $0 }
            )
        }
    }

    // MARK: - Detail Column (Regular Width)

    @ViewBuilder
    private var detailColumn: some View {
        if router.showingSearch {
            searchDetailColumn
        } else {
            switch router.selectedDestination {
            case .entityType:
                if let entityID = router.selectedEntityID,
                   let entity = campaign.allEntityInstances.first(where: { $0.id == entityID }) {
                    EntityDetailView(
                        entity: entity,
                        campaign: campaign,
                        onNavigateToEntity: { target in
                            router.navigateToEntity(target)
                        },
                        onNavigateToDay: { day in
                            router.navigateToDay(day)
                        }
                    )
                } else {
                    QuillEmptyState(
                        icon: "sidebar.right",
                        title: "No Selection",
                        message: "Select an entity from the list to view and edit its details."
                    )
                }
            case .calendar:
                calendarDetailColumn
            case .schema:
                traitGroupDetailColumn
            case .mechanics:
                mechanicDetailColumn
            case .clocks:
                QuillEmptyState(icon: "clock.fill", title: "Clocks", message: "Manage your progress clocks from the list.")
            case .sharing:
                QuillEmptyState(icon: "antenna.radiowaves.left.and.right", title: "Sharing", message: "Push campaign data to players at the table.")
            case .export:
                QuillEmptyState(icon: "square.and.arrow.up", title: "Export", message: "Save your campaign as a portable .quill bundle.")
            case .help:
                QuillEmptyState(icon: "questionmark.circle", title: "Help", message: "Browse the glossary to learn about Quill's concepts.")
            case .settings:
                QuillEmptyState(icon: "gearshape", title: "Settings", message: "Configure campaign name and metadata.")
            case .search, .none:
                QuillEmptyState(icon: "book.pages", title: campaign.name, message: "Select a section from the sidebar to get started.")
            }
        }
    }

    // MARK: - Search Detail

    @ViewBuilder
    private var searchDetailColumn: some View {
        if let entity = router.searchSelectedEntity {
            EntityDetailView(
                entity: entity,
                campaign: campaign,
                onNavigateToEntity: { target in
                    router.navigateToEntity(target)
                },
                onNavigateToDay: { day in
                    router.navigateToDay(day)
                }
            )
        } else if let event = router.searchSelectedEvent, let cal = campaign.calendarSystem {
            searchEventInspector(event, cal: cal)
        } else if let mechanic = router.searchSelectedMechanic {
            MechanicReferenceCard(mechanic: mechanic, campaign: campaign, entity: nil)
        } else {
            QuillEmptyState(icon: "magnifyingglass", title: "Search Results", message: "Select a result from the list to view its details.")
        }
    }

    @ViewBuilder
    private func searchEventInspector(_ event: CalendarEvent, cal: CalendarSystem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // Event type badge
                HStack {
                    EventTypeBadge(event.resolvedEventType(in: campaign), size: 10)
                    if let et = event.resolvedEventType(in: campaign) {
                        Label(et.name, systemImage: et.iconName)
                            .font(.caption)
                            .foregroundStyle(Color(hex: et.colorHex))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.fill.tertiary).clipShape(Capsule())
                    }
                }

                // Date
                if let start = event.startDate {
                    SectionCard(title: "Date", icon: "calendar") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(start.displayString(in: cal)).font(.subheadline)
                            if let end = event.endDate {
                                Text("to \(end.displayString(in: cal))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                // Description
                if !event.eventDescription.isEmpty {
                    SectionCard(title: "Description", icon: "text.alignleft") {
                        Text(event.eventDescription).font(.subheadline)
                    }
                }

                // Linked entities — tappable navigation
                let refs = event.referencedEntities(in: campaign)
                if !refs.isEmpty {
                    SectionCard(title: "Linked Entities", icon: "link") {
                        ForEach(refs) { entity in
                            Button {
                                router.navigateToEntity(entity)
                            } label: {
                                HStack(spacing: 8) {
                                    if let type = entity.entityType {
                                        EntityTypeBadge(type, size: 24)
                                    }
                                    Text(entity.name).font(.subheadline)
                                    if entity.isRetired { RetiredBadge() }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                            .padding(.vertical, 2)
                        }
                    }
                }

                Spacer(minLength: 40)
            }
            .padding(QuillTheme.pageInset)
        }
    }

    // MARK: - Calendar Day Inspector

    @ViewBuilder
    private var calendarDetailColumn: some View {
        if let day = router.selectedDay, let cal = campaign.calendarSystem {
            ScrollView {
                VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                    // Day header
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.displayString(in: cal)).font(.title2.weight(.bold))
                            if isToday(day, cal: cal) {
                                Text("Current Campaign Date").font(.caption).foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        if !campaign.isReadOnly && !isToday(day, cal: cal) {
                            Button {
                                cal.currentDate = day
                                campaign.modifiedAt = Date()
                            } label: {
                                Label("Set as Today", systemImage: "sun.max.fill")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    // Day events
                    let dayEvents = campaign.allEvents.filter { e in
                        guard let s = e.startDate else { return false }
                        return s.year == day.year && s.monthIndex == day.monthIndex && s.day == day.day
                    }.sorted { $0.name < $1.name }

                    SectionCard(title: "Events (\(dayEvents.count))", icon: "calendar") {
                        if dayEvents.isEmpty {
                            Text("No events on this day")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } else {
                            ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                                VStack(alignment: .leading, spacing: 0) {
                                    Button { router.editingEvent = event } label: {
                                        HStack(alignment: .top, spacing: 10) {
                                            EventTypeBadge(event.resolvedEventType(in: campaign), size: 8)
                                                .padding(.top, 5)
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack {
                                                    Text(event.name).font(.subheadline.weight(.medium))
                                                    Spacer()
                                                    if let et = event.resolvedEventType(in: campaign) {
                                                        Label(et.name, systemImage: et.iconName)
                                                            .font(.caption2)
                                                            .foregroundStyle(Color(hex: et.colorHex))
                                                            .padding(.horizontal, 6)
                                                            .padding(.vertical, 2)
                                                            .background(.fill.tertiary)
                                                            .clipShape(Capsule())
                                                    }
                                                }
                                                if !event.eventDescription.isEmpty {
                                                    Text(event.eventDescription)
                                                        .font(.caption)
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(3)
                                                }
                                                // Tappable entity references
                                                let refs = event.referencedEntities(in: campaign)
                                                if !refs.isEmpty {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: "link").font(.caption2)
                                                        ForEach(refs) { ref in
                                                            Button {
                                                                router.navigateToEntity(ref)
                                                            } label: {
                                                                Text(ref.name)
                                                                    .font(.caption2)
                                                                    .underline()
                                                            }
                                                            .buttonStyle(.plain)
                                                        }
                                                    }
                                                    .foregroundStyle(.tertiary)
                                                }
                                            }
                                        }
                                        .padding(.vertical, 6)
                                    }
                                    .buttonStyle(.plain)
                                    if index < dayEvents.count - 1 { Divider().opacity(0.5) }
                                }
                            }
                        }
                    }

                    // Related clocks
                    let associatedClockIDs = Set(dayEvents.compactMap(\.associatedClockID))
                    let associatedClocks = campaign.allClocks.filter { associatedClockIDs.contains($0.id) }
                    if !associatedClocks.isEmpty {
                        SectionCard(title: "Related Clocks", icon: "clock.fill") {
                            ForEach(associatedClocks) { clock in
                                DashboardClockCard(clock: clock).padding(.vertical, 2)
                            }
                        }
                    }

                    // New event button
                    if !campaign.isReadOnly {
                        Button { router.showingNewEventForDay = true } label: {
                            Label("New Event on This Day", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    Spacer(minLength: 40)
                }
                .padding(QuillTheme.pageInset)
            }
            .sheet(item: $router.editingEvent) { evt in
                if let cal = campaign.calendarSystem {
                    EventEditorView(campaign: campaign, calendarSystem: cal, event: evt)
                        .quillSheet()
                }
            }
            .sheet(isPresented: $router.showingNewEventForDay) {
                if let cal = campaign.calendarSystem {
                    EventEditorView(campaign: campaign, calendarSystem: cal, event: nil, defaultDate: router.selectedDay)
                        .quillSheet()
                }
            }
        } else {
            QuillEmptyState(icon: "calendar", title: "Calendar", message: "Click a day on the calendar to see its events and clocks.")
        }
    }

    private func isToday(_ day: CalendarDate, cal: CalendarSystem) -> Bool {
        guard let c = cal.currentDate else { return false }
        return c.year == day.year && c.monthIndex == day.monthIndex && c.day == day.day
    }

    // MARK: - Trait Group Inspector

    @ViewBuilder
    private var traitGroupDetailColumn: some View {
        if let gid = router.selectedTraitGroupID,
           let group = campaign.allTraitGroups.first(where: { $0.id == gid }) {
            TraitGroupDetailView(traitGroup: group, campaign: campaign)
        } else {
            QuillEmptyState(icon: "square.stack.3d.up", title: "Trait Groups", message: "Select a trait group to view and edit its properties.")
        }
    }

    // MARK: - Mechanic Inspector

    @ViewBuilder
    private var mechanicDetailColumn: some View {
        if let mid = router.selectedMechanicID,
           let mechanic = campaign.allMechanics.first(where: { $0.id == mid }) {
            MechanicReferenceCard(mechanic: mechanic, campaign: campaign, entity: nil)
        } else {
            QuillEmptyState(icon: "book.closed", title: "Mechanics", message: "Select a mechanic to view its reference card.")
        }
    }

    // MARK: - Helpers

    private var sortedEntityTypes: [EntityType] {
        campaign.allEntityTypes.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func deleteEntityTypes(at offsets: IndexSet) {
        let sorted = sortedEntityTypes
        for index in offsets {
            let et = sorted[index]
            for inst in et.allInstances { modelContext.delete(inst) }
            modelContext.delete(et)
        }
    }

    private var isHostingP2P: Bool {
        sessionManager.role == .host
    }
}

// MARK: - Current Date Sidebar Row

struct CurrentDateRow: View {
    let calendarSystem: CalendarSystem
    let currentDate: CalendarDate

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Current Date")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(currentDate.displayString(in: calendarSystem))
                .font(.caption.weight(.medium))
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Compact Entity List

/// Wraps entity list for compact layouts — tapping pushes to entity detail via NavigationStack.
struct CompactEntityListView: View {
    @Bindable var campaign: Campaign
    @Bindable var entityType: EntityType
    let router: NavigationRouter
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewEntity = false
    @State private var showRetired = false

    var body: some View {
        List {
            // Inline quick-create
            if !campaign.isReadOnly {
                Section {
                    QuickCreateField(
                        placeholder: "New \(entityType.name)..."
                    ) { name in
                        let instance = EntityInstance(
                            name: name,
                            entityType: entityType,
                            campaign: campaign
                        )
                        modelContext.insert(instance)
                        campaign.modifiedAt = Date()
                        router.compactPath.append(.entityDetail(instance.id))
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                    .listRowSeparator(.hidden)
                }
            }

            // Active entities
            let active = entityType.allInstances
                .filter { !$0.isRetired }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            if !active.isEmpty {
                Section(active.count == 1 ? "1 Active" : "\(active.count) Active") {
                    ForEach(active) { instance in
                        NavigationLink(value: CompactDestination.entityDetail(instance.id)) {
                            EntityCardRow(entity: instance, campaign: campaign)
                        }
                    }
                }
            }

            // Retired entities
            let retired = entityType.allInstances
                .filter { $0.isRetired }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            if !retired.isEmpty {
                Section {
                    DisclosureGroup("\(retired.count) Retired", isExpanded: $showRetired) {
                        ForEach(retired) { instance in
                            NavigationLink(value: CompactDestination.entityDetail(instance.id)) {
                                EntityCardRow(entity: instance, campaign: campaign)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(entityType.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingNewEntity = true } label: {
                    Label("New \(entityType.name)", systemImage: "plus")
                }
            }
        }
        .overlay {
            if entityType.allInstances.isEmpty {
                QuillEmptyState(
                    icon: entityType.iconName,
                    title: "No \(entityType.name) Yet",
                    message: "Type a name above or tap + to create your first \(entityType.name.lowercased()).",
                    buttonTitle: "New \(entityType.name)",
                    action: { showingNewEntity = true }
                )
            }
        }
        .sheet(isPresented: $showingNewEntity) {
            NewEntityView(entityType: entityType, campaign: campaign)
                .quillSheet()
        }
    }
}

// MARK: - Compact Calendar Day View

/// Full-screen calendar day detail for compact layouts (pushed onto NavigationStack).
struct CompactCalendarDayView: View {
    @Bindable var campaign: Campaign
    let calendarSystem: CalendarSystem
    let day: CalendarDate
    @State private var editingEvent: CalendarEvent?
    @State private var showingNewEvent = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // Date header
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(day.displayString(in: calendarSystem))
                            .font(.title2.weight(.bold))
                        if isToday {
                            Text("Current Campaign Date")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    Spacer()
                }

                // Events
                let dayEvents = campaign.allEvents.filter { e in
                    guard let s = e.startDate else { return false }
                    return s.year == day.year && s.monthIndex == day.monthIndex && s.day == day.day
                }.sorted { $0.name < $1.name }

                SectionCard(title: "Events (\(dayEvents.count))", icon: "calendar") {
                    if dayEvents.isEmpty {
                        Text("No events on this day")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                            VStack(alignment: .leading, spacing: 0) {
                                Button { editingEvent = event } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        EventTypeBadge(event.resolvedEventType(in: campaign), size: 8)
                                            .padding(.top, 5)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(event.name).font(.subheadline.weight(.medium))
                                            if !event.eventDescription.isEmpty {
                                                Text(event.eventDescription)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(3)
                                            }
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                                if index < dayEvents.count - 1 { Divider().opacity(0.5) }
                            }
                        }
                    }
                }

                if !campaign.isReadOnly {
                    Button { showingNewEvent = true } label: {
                        Label("New Event on This Day", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Spacer(minLength: 40)
            }
            .padding(QuillTheme.pageInset)
        }
        .navigationTitle("Day \(day.day)")
        .sheet(item: $editingEvent) { evt in
            EventEditorView(campaign: campaign, calendarSystem: calendarSystem, event: evt)
                .quillSheet()
        }
        .sheet(isPresented: $showingNewEvent) {
            EventEditorView(campaign: campaign, calendarSystem: calendarSystem, event: nil, defaultDate: day)
                .quillSheet()
        }
    }

    private var isToday: Bool {
        guard let c = calendarSystem.currentDate else { return false }
        return c.year == day.year && c.monthIndex == day.monthIndex && c.day == day.day
    }
}
