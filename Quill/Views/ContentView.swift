import SwiftUI
import SwiftData

// MARK: - Content View (Three-Column Layout)

struct ContentView: View {
    @Bindable var campaign: Campaign
    var onClose: () -> Void

    // Navigation state
    @State private var selectedDestination: SidebarDestination?
    @State private var selectedEntityID: UUID?
    @State private var selectedDay: CalendarDate?
    @State private var selectedTraitGroupID: UUID?
    @State private var selectedMechanicID: UUID?
    @State private var searchText = ""
    @State private var showingSearch = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var showingNewEntityType = false
    @State private var editingEvent: CalendarEvent?
    @State private var showingNewEventForDay = false

    // Search result selection (shown in detail column)
    @State private var searchSelectedEntity: EntityInstance?
    @State private var searchSelectedEvent: CalendarEvent?
    @State private var searchSelectedMechanic: ResolutionMechanic?

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } content: {
            contentColumn
                .navigationSplitViewColumnWidth(min: 280, ideal: 360, max: 520)
        } detail: {
            detailColumn
        }
        .navigationSplitViewStyle(.balanced)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search entities, events...")
        .onSubmit(of: .search) {
            showingSearch = true
            selectedDestination = nil
        }
        .onChange(of: searchText) { _, newValue in
            showingSearch = !newValue.isEmpty
            if showingSearch { selectedDestination = nil }
            // Clear search selections when query changes
            searchSelectedEntity = nil
            searchSelectedEvent = nil
            searchSelectedMechanic = nil
        }
        .onChange(of: selectedDestination) { _, _ in
            showingSearch = false
            selectedEntityID = nil
            selectedDay = nil
            selectedTraitGroupID = nil
            selectedMechanicID = nil
            searchSelectedEntity = nil
            searchSelectedEvent = nil
            searchSelectedMechanic = nil
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selectedDestination) {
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
                    Button { showingNewEntityType = true } label: {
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
                    Label("Share", systemImage: "antenna.radiowaves.left.and.right")
                        .tag(SidebarDestination.sharing)
                    Label("Export", systemImage: "square.and.arrow.up")
                        .tag(SidebarDestination.export)
                }
            }

            Section {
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
        }
        .sheet(isPresented: $showingNewEntityType) {
            NewEntityTypeView(campaign: campaign)
        }
    }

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

    // MARK: - Content Column

    @ViewBuilder
    private var contentColumn: some View {
        if showingSearch {
            SearchView(
                campaign: campaign,
                searchText: $searchText,
                onSelectEntity: { entity in
                    searchSelectedEntity = entity
                    searchSelectedEvent = nil
                    searchSelectedMechanic = nil
                },
                onSelectEvent: { event in
                    searchSelectedEvent = event
                    searchSelectedEntity = nil
                    searchSelectedMechanic = nil
                },
                onSelectMechanic: { mechanic in
                    searchSelectedMechanic = mechanic
                    searchSelectedEntity = nil
                    searchSelectedEvent = nil
                }
            )
        } else if let dest = selectedDestination {
            switch dest {
            case .entityType(let typeID):
                if let entityType = campaign.allEntityTypes.first(where: { $0.id == typeID }) {
                    EntityListView(campaign: campaign, entityType: entityType, selectedEntityID: $selectedEntityID)
                } else {
                    QuillEmptyState(icon: "questionmark.folder", title: "Not Found", message: "Entity type no longer exists.")
                }
            case .calendar:
                CalendarView(campaign: campaign, selectedDay: $selectedDay)
            case .clocks:
                ClockListView(campaign: campaign)
            case .mechanics:
                MechanicListView(campaign: campaign, selectedMechanicID: $selectedMechanicID)
            case .schema:
                TraitGroupListView(campaign: campaign, selectedTraitGroupID: $selectedTraitGroupID)
            case .sharing:
                P2PHostView(campaign: campaign)
            case .export:
                ExportCampaignView(campaign: campaign)
            case .settings:
                CampaignSettingsView(campaign: campaign)
            case .search:
                SearchView(campaign: campaign, searchText: $searchText)
            }
        } else {
            CampaignDashboardView(campaign: campaign, onNavigate: { selectedDestination = $0 }, onSelectEntity: { selectedEntityID = $0 })
        }
    }

    // MARK: - Detail Column

    @ViewBuilder
    private var detailColumn: some View {
        if showingSearch {
            searchDetailColumn
        } else {
            switch selectedDestination {
            case .entityType:
                if let entityID = selectedEntityID,
                   let entity = campaign.allEntityInstances.first(where: { $0.id == entityID }) {
                    EntityDetailView(entity: entity, campaign: campaign)
                } else {
                    QuillEmptyState(icon: "sidebar.right", title: "No Selection", message: "Select an entity from the list to view and edit its details.")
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
        if let entity = searchSelectedEntity {
            EntityDetailView(entity: entity, campaign: campaign)
        } else if let event = searchSelectedEvent, let cal = campaign.calendarSystem {
            searchEventInspector(event, cal: cal)
        } else if let mechanic = searchSelectedMechanic {
            MechanicReferenceCard(mechanic: mechanic, campaign: campaign, entity: nil)
        } else {
            QuillEmptyState(icon: "magnifyingglass", title: "Search Results", message: "Select a result from the list to view its details.")
        }
    }

    @ViewBuilder
    private func searchEventInspector(_ event: CalendarEvent, cal: CalendarSystem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    EventTypeBadge(event.resolvedEventType(in: campaign), size: 10)
                    // ...
                    if let et = event.resolvedEventType(in: campaign) {
                        Label(et.name, systemImage: et.iconName)
                            .font(.caption)
                            .foregroundStyle(Color(hex: et.colorHex))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.fill.tertiary).clipShape(Capsule())
                    }
                }
                if let start = event.startDate {
                    SectionCard(title: "Date", icon: "calendar") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(start.displayString(in: cal)).font(.subheadline)
                            if let end = event.endDate { Text("to \(end.displayString(in: cal))").font(.subheadline).foregroundStyle(.secondary) }
                        }
                    }
                }
                if !event.eventDescription.isEmpty {
                    SectionCard(title: "Description", icon: "text.alignleft") { Text(event.eventDescription).font(.subheadline) }
                }
                let refs = event.referencedEntities(in: campaign)
                if !refs.isEmpty {
                    SectionCard(title: "Linked Entities", icon: "link") {
                        ForEach(refs) { entity in
                            HStack(spacing: 8) {
                                if let type = entity.entityType { EntityTypeBadge(type, size: 24) }
                                Text(entity.name).font(.subheadline)
                                if entity.isRetired { RetiredBadge() }
                            }.padding(.vertical, 2)
                        }
                    }
                }
                Spacer(minLength: 40)
            }.padding(24)
        }
    }

    // MARK: - Calendar Day Inspector

    @ViewBuilder
    private var calendarDetailColumn: some View {
        if let day = selectedDay, let cal = campaign.calendarSystem {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.displayString(in: cal)).font(.title2.weight(.bold))
                            if isToday(day, cal: cal) {
                                Text("Current Campaign Date").font(.caption).foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        if !campaign.isReadOnly && !isToday(day, cal: cal) {
                            Button { cal.currentDate = day; campaign.modifiedAt = Date() } label: {
                                Label("Set as Today", systemImage: "sun.max.fill")
                            }.buttonStyle(.bordered).controlSize(.small)
                        }
                    }

                    let dayEvents = campaign.allEvents.filter { e in
                        guard let s = e.startDate else { return false }
                        return s.year == day.year && s.monthIndex == day.monthIndex && s.day == day.day
                    }.sorted { $0.name < $1.name }

                    SectionCard(title: "Events (\(dayEvents.count))", icon: "calendar") {
                        if dayEvents.isEmpty {
                            Text("No events on this day").font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 4)
                        } else {
                            ForEach(Array(dayEvents.enumerated()), id: \.element.id) { index, event in
                                VStack(alignment: .leading, spacing: 0) {
                                    Button { editingEvent = event } label: {
                                        HStack(alignment: .top, spacing: 10) {
                                            Circle().fill(event.category == .session ? Color.blue : Color.orange).frame(width: 8, height: 8).padding(.top, 5)
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack {
                                                    Text(event.name).font(.subheadline.weight(.medium))
                                                    Spacer()
                                                    Text(event.category.displayName).font(.caption2).padding(.horizontal, 6).padding(.vertical, 2).background(.fill.tertiary).clipShape(Capsule())
                                                }
                                                if !event.eventDescription.isEmpty {
                                                    Text(event.eventDescription).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                                                }
                                                let refs = event.referencedEntities(in: campaign)
                                                if !refs.isEmpty {
                                                    HStack(spacing: 4) { Image(systemName: "link").font(.caption2); Text(refs.map(\.name).joined(separator: ", ")).lineLimit(1) }.font(.caption2).foregroundStyle(.tertiary)
                                                }
                                            }
                                        }.padding(.vertical, 6)
                                    }.buttonStyle(.plain)
                                    if index < dayEvents.count - 1 { Divider() }
                                }
                            }
                        }
                    }

                    let associatedClockIDs = Set(dayEvents.compactMap(\.associatedClockID))
                    let associatedClocks = campaign.allClocks.filter { associatedClockIDs.contains($0.id) }
                    if !associatedClocks.isEmpty {
                        SectionCard(title: "Related Clocks", icon: "clock.fill") {
                            ForEach(associatedClocks) { clock in
                                DashboardClockCard(clock: clock).padding(.vertical, 2)
                            }
                        }
                    }

                    if !campaign.isReadOnly {
                        Button { showingNewEventForDay = true } label: {
                            Label("New Event on This Day", systemImage: "plus").frame(maxWidth: .infinity)
                        }.buttonStyle(.bordered)
                    }
                    Spacer(minLength: 40)
                }.padding(24)
            }
            .sheet(item: $editingEvent) { evt in
                if let cal = campaign.calendarSystem { EventEditorView(campaign: campaign, calendarSystem: cal, event: evt) }
            }
            .sheet(isPresented: $showingNewEventForDay) {
                if let cal = campaign.calendarSystem { EventEditorView(campaign: campaign, calendarSystem: cal, event: nil, defaultDate: selectedDay) }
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
        if let gid = selectedTraitGroupID, let group = campaign.allTraitGroups.first(where: { $0.id == gid }) {
            TraitGroupDetailView(traitGroup: group, campaign: campaign)
        } else {
            QuillEmptyState(icon: "square.stack.3d.up", title: "Trait Groups", message: "Select a trait group to view and edit its properties.")
        }
    }

    // MARK: - Mechanic Inspector

    @ViewBuilder
    private var mechanicDetailColumn: some View {
        if let mid = selectedMechanicID, let mechanic = campaign.allMechanics.first(where: { $0.id == mid }) {
            MechanicReferenceCard(mechanic: mechanic, campaign: campaign, entity: nil)
        } else {
            QuillEmptyState(icon: "book.closed", title: "Mechanics", message: "Select a mechanic to view its reference card.")
        }
    }
}

// MARK: - Current Date Sidebar Row

struct CurrentDateRow: View {
    let calendarSystem: CalendarSystem; let currentDate: CalendarDate
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Current Date").font(.caption2).foregroundStyle(.secondary)
            Text(currentDate.displayString(in: calendarSystem)).font(.caption.weight(.medium))
        }.padding(.vertical, 2)
    }
}

// MARK: - Campaign Dashboard

struct CampaignDashboardView: View {
    @Bindable var campaign: Campaign
    var onNavigate: (SidebarDestination) -> Void = { _ in }
    var onSelectEntity: (UUID) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(campaign.name).font(.title.weight(.bold))
                    if !campaign.campaignDescription.isEmpty { Text(campaign.campaignDescription).font(.subheadline).foregroundStyle(.secondary) }
                }.padding(.horizontal, 20).padding(.top, 16)

                if let cal = campaign.calendarSystem, !campaign.isReadOnly {
                    CurrentDateAdvancer(campaign: campaign, calendarSystem: cal).padding(.horizontal, 20)
                }

                let activeClocks = campaign.allClocks.filter { !$0.isComplete }.sorted { $0.sortOrder < $1.sortOrder }
                if !activeClocks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { Label("Active Clocks", systemImage: "clock.fill").font(.headline); Spacer(); Button("See All") { onNavigate(.clocks) }.font(.caption).foregroundStyle(.accent) }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(activeClocks.prefix(6)) { clock in DashboardClockCard(clock: clock) }
                        }
                    }.padding(.horizontal, 20)
                }

                let recentEntities = campaign.allEntityInstances.sorted { $0.modifiedAt > $1.modifiedAt }.prefix(6)
                if !recentEntities.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Recently Modified", systemImage: "clock.arrow.circlepath").font(.headline)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(Array(recentEntities)) { entity in
                                DashboardEntityCard(entity: entity) {
                                    if let typeID = entity.entityType?.id {
                                        onNavigate(.entityType(typeID))
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { onSelectEntity(entity.id) }
                                    }
                                }
                            }
                        }
                    }.padding(.horizontal, 20)
                }

                if campaign.allEntityTypes.isEmpty && !campaign.isReadOnly {
                    VStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.system(size: 36)).foregroundStyle(.tertiary)
                        Text("Get Started").font(.title3.weight(.semibold))
                        Text("Build your campaign's schema by defining trait groups, then compose them into entity types.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 360)
                        if campaign.allTraitGroups.isEmpty {
                            Button { onNavigate(.schema) } label: { Label("Create Trait Groups", systemImage: "square.stack.3d.up").frame(maxWidth: 240) }.buttonStyle(.borderedProminent)
                        }
                    }.padding(.vertical, 30).frame(maxWidth: .infinity)
                }
                Spacer(minLength: 40)
            }
        }
        .navigationTitle("Dashboard")
        #if os(macOS)
        .background(Color(.windowBackgroundColor).opacity(0.5))
        #endif
    }
}

// MARK: - Dashboard Entity Card
struct DashboardEntityCard: View {
    let entity: EntityInstance; let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                if let et = entity.entityType { EntityTypeBadge(et, size: 32) }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) { Text(entity.name).font(.subheadline.weight(.medium)).lineLimit(1); if entity.isRetired { RetiredBadge() } }
                    Text(entity.entityType?.name ?? "Unknown").font(.caption).foregroundStyle(.secondary)
                }; Spacer()
            }.padding(10).background(.background).clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
        }.buttonStyle(.plain).opacity(entity.isRetired ? 0.6 : 1.0)
    }
}

// MARK: - Current Date Advancer
struct CurrentDateAdvancer: View {
    @Bindable var campaign: Campaign; let calendarSystem: CalendarSystem
    var body: some View {
        if let current = calendarSystem.currentDate {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) { Text("Campaign Date").font(.caption.weight(.semibold)).foregroundStyle(.secondary); Text(current.displayString(in: calendarSystem)).font(.title3.weight(.semibold)) }
                Spacer()
                HStack(spacing: 6) {
                    Button { retreatDay() } label: { Image(systemName: "chevron.left").frame(width: 28, height: 28) }.buttonStyle(.bordered)
                    Button { advanceDay() } label: { Image(systemName: "chevron.right").frame(width: 28, height: 28) }.buttonStyle(.bordered)
                }
            }.padding(14).background(.background).clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.5), lineWidth: 0.5))
        }
    }
    private func advanceDay() {
        guard var c = calendarSystem.currentDate else { return }; let m = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }; guard let mo = m[safe: c.monthIndex] else { return }
        if c.day < mo.dayCount { c.day += 1 } else if c.monthIndex < m.count - 1 { c.monthIndex += 1; c.day = 1 } else { c.year += 1; c.monthIndex = 0; c.day = 1 }
        calendarSystem.currentDate = c; campaign.modifiedAt = Date()
    }
    private func retreatDay() {
        guard var c = calendarSystem.currentDate else { return }; let m = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }
        if c.day > 1 { c.day -= 1 } else if c.monthIndex > 0 { c.monthIndex -= 1; c.day = m[safe: c.monthIndex]?.dayCount ?? 1 } else if c.year > calendarSystem.startingYear { c.year -= 1; c.monthIndex = m.count - 1; c.day = m.last?.dayCount ?? 1 }
        calendarSystem.currentDate = c; campaign.modifiedAt = Date()
    }
}

// NOTE: ReceivedCampaignBanner is defined in P2PViews.swift — do not duplicate here.
