import SwiftUI
import SwiftData

// MARK: - Calendar View

struct CalendarView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var viewedComponents: CalendarComponents?
    @State private var selectedEpochDay: Int?
    @State private var showNewEvent = false

    private var calendar: CalendarSystem? { campaign.calendarSystem }

    var body: some View {
        Group {
            if let cal = calendar, cal.math.isValid {
                calendarBody(cal)
            } else {
                EmptyHint(icon: "calendar.badge.exclamationmark", title: "No calendar structure",
                          message: "Define months and weekdays under Settings to use the calendar.")
            }
        }
        .navigationTitle("Calendar")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Event", systemImage: "plus") { showNewEvent = true }
            }
        }
        .sheet(isPresented: $showNewEvent) {
            if let cal = calendar {
                NewEventSheet(campaign: campaign,
                              defaultEpochDay: selectedEpochDay ?? cal.currentEpochDay) { event in
                    router.navigate(to: .event(id: event.id))
                }
            }
        }
    }

    private func calendarBody(_ cal: CalendarSystem) -> some View {
        let math = cal.math
        let viewed = viewedComponents
            ?? math.components(forEpochDay: cal.currentEpochDay ?? 0)

        return ScrollView {
            VStack(spacing: 12) {
                monthHeader(viewed, math: math)
                monthGrid(viewed, cal: cal, math: math)
                if let selected = selectedEpochDay {
                    dayDetail(selected, cal: cal)
                }
                undatedEvents
            }
            .padding()
        }
    }

    // MARK: Header

    private func monthHeader(_ viewed: CalendarComponents, math: CalendarMath) -> some View {
        HStack {
            Button("Previous", systemImage: "chevron.left") { step(viewed, by: -1, math: math) }
                .labelStyle(.iconOnly)
            Spacer()
            VStack {
                Text(math.months[viewed.monthIndex].name).font(.headline)
                Text("Year \(viewed.year)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Today", systemImage: "smallcircle.filled.circle") {
                viewedComponents = nil
                selectedEpochDay = calendar?.currentEpochDay
            }
            .labelStyle(.iconOnly)
            .help("Jump to current date")
            Button("Next", systemImage: "chevron.right") { step(viewed, by: 1, math: math) }
                .labelStyle(.iconOnly)
        }
    }

    private func step(_ viewed: CalendarComponents, by delta: Int, math: CalendarMath) {
        var monthIndex = viewed.monthIndex + delta
        var year = viewed.year
        if monthIndex < 0 { monthIndex = math.months.count - 1; year -= 1 }
        if monthIndex >= math.months.count { monthIndex = 0; year += 1 }
        viewedComponents = CalendarComponents(year: year, monthIndex: monthIndex, day: 1)
    }

    // MARK: Grid

    private func monthGrid(_ viewed: CalendarComponents, cal: CalendarSystem, math: CalendarMath) -> some View {
        let weekLength = max(math.weekLength, 1)
        let firstOfMonth = math.epochDay(for: CalendarComponents(year: viewed.year, monthIndex: viewed.monthIndex, day: 1))
        let dayCount = math.months[viewed.monthIndex].dayCount
        let leadingBlanks = math.weekdayIndex(forEpochDay: firstOfMonth) ?? 0
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: weekLength)

        return VStack(spacing: 4) {
            if math.weekLength > 0 {
                LazyVGrid(columns: columns, spacing: 4) {
                    ForEach(math.weekDays, id: \.id) { day in
                        Text(String(day.name.prefix(2)))
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            LazyVGrid(columns: columns, spacing: 4) {
                // Negative IDs for blanks so they never collide with day numbers.
                ForEach(-max(leadingBlanks, 0)..<0, id: \.self) { _ in Color.clear.frame(height: 40) }
                ForEach(1...dayCount, id: \.self) { day in
                    dayCell(epochDay: firstOfMonth + day - 1, dayNumber: day, cal: cal)
                }
            }
        }
    }

    private func dayCell(epochDay: Int, dayNumber: Int, cal: CalendarSystem) -> some View {
        let isCurrent = cal.currentEpochDay == epochDay
        let isSelected = selectedEpochDay == epochDay
        let dayEvents = events(on: epochDay)

        return Button {
            selectedEpochDay = epochDay
        } label: {
            VStack(spacing: 2) {
                Text("\(dayNumber)")
                    .font(.callout)
                    .fontWeight(isCurrent ? .bold : .regular)
                HStack(spacing: 2) {
                    ForEach(dayEvents.prefix(3), id: \.id) { event in
                        Circle()
                            .fill(Color(hex: event.eventType?.colorHex ?? "#999999"))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.accentColor.opacity(0.2)
                          : isCurrent ? Color.accentColor.opacity(0.1) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isCurrent ? Color.accentColor : .clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: Day detail

    private func dayDetail(_ epochDay: Int, cal: CalendarSystem) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(cal.displayString(forEpochDay: epochDay)).font(.headline)
                        if let weekday = cal.math.weekdayName(forEpochDay: epochDay) {
                            Text(weekday).font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(cal.cycles, id: \.id) { cycle in
                            if let phase = cal.math.phase(of: cycle, forEpochDay: epochDay) {
                                Text("\(cycle.name): \(phase)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer()
                    if cal.currentEpochDay != epochDay {
                        Button("Set as Current") {
                            modelContext.performUndoable("Set Current Date") {
                                cal.currentEpochDay = epochDay
                                campaign.touch()
                            }
                        }
                    }
                }
                Divider()
                let dayEvents = events(on: epochDay)
                if dayEvents.isEmpty {
                    Text("No events").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(dayEvents, id: \.id) { event in
                    Button {
                        router.navigate(to: .event(id: event.id))
                    } label: {
                        HStack {
                            if let type = event.eventType {
                                Image(systemName: type.iconName)
                                    .foregroundStyle(Color(hex: type.colorHex))
                            }
                            Text(event.name)
                            Spacer()
                            AudienceBadge(audience: event.audience)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var undatedEvents: some View {
        let undated = campaign.allEvents
            .filter { !$0.isArchived && $0.startEpochDay == nil }
            .sorted { $0.modifiedAt > $1.modifiedAt }
        if !undated.isEmpty {
            GroupBox("Undated") {
                ForEach(undated, id: \.id) { event in
                    Button {
                        router.navigate(to: .event(id: event.id))
                    } label: {
                        HStack { Text(event.name); Spacer() }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func events(on epochDay: Int) -> [CalendarEvent] {
        campaign.allEvents.filter { event in
            guard !event.isArchived, let start = event.startEpochDay else { return false }
            let end = event.endEpochDay ?? start
            return (start...max(start, end)).contains(epochDay)
        }
        .sorted { $0.sortOrder < $1.sortOrder }
    }
}

// MARK: - New Event

struct NewEventSheet: View {
    let campaign: Campaign
    let defaultEpochDay: Int?
    let onCreate: (CalendarEvent) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var typeID: UUID?
    @State private var dated = true

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Type", selection: $typeID) {
                    Text("Choose…").tag(Optional<UUID>.none)
                    ForEach(eventTypes, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                Toggle("On the calendar", isOn: $dated)
                if dated, let day = defaultEpochDay, let cal = campaign.calendarSystem {
                    LabeledContent("Date", value: cal.displayString(forEpochDay: day))
                }
            }
            .formStyle(.grouped)
            .onAppear { typeID = eventTypes.first?.id }
            .navigationTitle("New Event")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 260)
        #endif
    }

    private var eventTypes: [EventType] {
        campaign.allEventTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func create() {
        let event = modelContext.performUndoable("Create Event") {
            let event = CalendarEvent(
                name: name.trimmingCharacters(in: .whitespaces),
                startEpochDay: dated ? defaultEpochDay : nil,
                eventType: eventTypes.first { $0.id == typeID }
            )
            event.campaign = campaign
            modelContext.insert(event)
            return event
        }
        dismiss()
        onCreate(event)
    }
}

// MARK: - Event Detail

struct EventDetailView: View {
    @Bindable var event: CalendarEvent
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router
    @State private var showEntityPicker = false
    @State private var showThreadPicker = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $event.name)
                    .font(.title3.bold())
                    .onSubmit { event.touch() }
                Picker("Type", selection: typeBinding) {
                    Text("None").tag(Optional<UUID>.none)
                    ForEach(eventTypes, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
                audienceRow
            }

            dateSection

            Section("Notes") {
                TextEditor(text: descriptionBinding).frame(minHeight: 80)
                if !event.eventDescription.isEmpty {
                    RichTextDisplay(source: event.eventDescription, campaign: campaign)
                        .font(.callout)
                }
                Text("Link entities inline with [[entity:ID]] tokens; mentions become attachments on save.")
                    .font(.caption2).foregroundStyle(.secondary)
            }

            entitiesSection
            threadsSection
            clockTicksSection
        }
        .formStyle(.grouped)
        .navigationTitle(event.name)
        .sheet(isPresented: $showEntityPicker) {
            EventEntityPickerSheet(event: event, campaign: campaign)
        }
        .sheet(isPresented: $showThreadPicker) {
            EventThreadPickerSheet(event: event, campaign: campaign)
        }
        .onDisappear {
            event.syncMentions { id in campaign.allEntityInstances.first { $0.id == id } }
            if modelContext.hasChanges { try? modelContext.save() }
        }
    }

    private var eventTypes: [EventType] {
        campaign.allEventTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var typeBinding: Binding<UUID?> {
        Binding(
            get: { event.eventType?.id },
            set: { newID in
                modelContext.performUndoable("Change Event Type") {
                    event.eventType = eventTypes.first { $0.id == newID }
                    event.touch()
                }
            }
        )
    }

    private var descriptionBinding: Binding<String> {
        Binding(get: { event.eventDescription },
                set: { event.eventDescription = $0; event.touch() })
    }

    private var audienceRow: some View {
        HStack {
            Text("Visibility")
            Spacer()
            Menu {
                Button("GM Only") { setAudience(.gmOnly) }
                Button("Party") { setAudience(.party) }
                ForEach(campaign.allPlayers.filter { !$0.isArchived }, id: \.id) { player in
                    Button(player.name) {
                        var ids = event.audience.kind == .players ? event.audience.playerIDs : []
                        if ids.contains(player.id) { ids.remove(player.id) } else { ids.insert(player.id) }
                        setAudience(.only(ids))
                    }
                }
            } label: {
                AudienceBadge(audience: event.audience)
            }
        }
    }

    private func setAudience(_ audience: Audience) {
        modelContext.performUndoable("Change Visibility") {
            event.audience = audience
            event.touch()
        }
    }

    // MARK: Date

    private var dateSection: some View {
        Section("Date") {
            if let cal = campaign.calendarSystem, cal.math.isValid {
                EpochDayPicker(label: "Start", epochDay: startBinding, calendar: cal)
                if event.startEpochDay != nil {
                    EpochDayPicker(label: "End", epochDay: endBinding, calendar: cal, clearable: true)
                }
            } else {
                Text("No calendar structure defined.").foregroundStyle(.secondary)
            }
        }
    }

    private var startBinding: Binding<Int?> {
        Binding(get: { event.startEpochDay },
                set: { new in
                    modelContext.performUndoable("Change Event Date") {
                        event.startEpochDay = new
                        if new == nil { event.endEpochDay = nil }
                        event.touch()
                    }
                })
    }

    private var endBinding: Binding<Int?> {
        Binding(get: { event.endEpochDay },
                set: { new in
                    modelContext.performUndoable("Change Event Date") {
                        event.endEpochDay = new.map { max($0, event.startEpochDay ?? $0) }
                        event.touch()
                    }
                })
    }

    // MARK: Attachments

    private var entitiesSection: some View {
        Section("Entities") {
            ForEach((event.entityLinks ?? []).sorted { $0.sortOrder < $1.sortOrder }, id: \.id) { link in
                if let entity = link.entity {
                    HStack {
                        Button(entity.name) { router.navigate(to: .entity(id: entity.id)) }
                            .buttonStyle(.plain)
                        Spacer()
                        Picker("", selection: roleBinding(link)) {
                            ForEach([EntityRole.present, .mentioned, .affected]) {
                                Text($0.displayName).tag($0)
                            }
                        }
                        .labelsHidden()
                        .fixedSize()
                        Button("Remove", systemImage: "minus.circle") {
                            modelContext.performUndoable("Unlink Entity") {
                                event.unlinkEntity(entity)
                                event.touch()
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
            }
            Button("Link Entity", systemImage: "plus") { showEntityPicker = true }
        }
    }

    private func roleBinding(_ link: EventEntityLink) -> Binding<EntityRole> {
        Binding(get: { link.role },
                set: { new in
                    modelContext.performUndoable("Change Role") {
                        link.role = new
                        event.touch()
                    }
                })
    }

    private var threadsSection: some View {
        Section("Threads Advanced") {
            ForEach(event.linkedThreads, id: \.id) { thread in
                HStack {
                    Button(thread.name) { router.navigate(to: .thread(id: thread.id)) }
                        .buttonStyle(.plain)
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") {
                        modelContext.performUndoable("Unlink Thread") {
                            event.unlinkThread(thread)
                            event.touch()
                        }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            Button("Link Thread", systemImage: "plus") { showThreadPicker = true }
        }
    }

    @ViewBuilder
    private var clockTicksSection: some View {
        let ticks = event.clockTicks ?? []
        if !ticks.isEmpty {
            Section("Clock Ticks Caused") {
                ForEach(ticks, id: \.id) { tick in
                    if let clock = tick.clock {
                        HStack {
                            Text(clock.name)
                            Spacer()
                            Text(tick.fill.displayName)
                                .font(.caption)
                                .foregroundStyle(tick.fill == .success ? .green : .red)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Epoch Day Picker

/// Structured date entry: year / month / day steppers bound to an epoch
/// day. Conversion runs through CalendarMath both ways.
struct EpochDayPicker: View {
    let label: String
    @Binding var epochDay: Int?
    let calendar: CalendarSystem
    var clearable = false

    var body: some View {
        let math = calendar.math
        if let day = epochDay {
            let components = math.components(forEpochDay: day)
            VStack(alignment: .leading) {
                HStack {
                    Text(label)
                    Spacer()
                    Text(calendar.displayString(forEpochDay: day))
                        .font(.caption).foregroundStyle(.secondary)
                    if clearable {
                        Button("Clear", systemImage: "xmark.circle.fill") { epochDay = nil }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                HStack {
                    Stepper("Y \(components.year)", value: yearBinding(components, math: math))
                        .fixedSize()
                    Picker("", selection: monthBinding(components, math: math)) {
                        ForEach(Array(math.months.enumerated()), id: \.offset) { index, month in
                            Text(month.name).tag(index)
                        }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Stepper("D \(components.day)", value: dayBinding(components, math: math),
                            in: 1...math.months[components.monthIndex].dayCount)
                        .fixedSize()
                }
                .font(.callout)
            }
        } else {
            HStack {
                Text(label)
                Spacer()
                Button("Set") { epochDay = calendar.currentEpochDay ?? 0 }
            }
        }
    }

    private func yearBinding(_ c: CalendarComponents, math: CalendarMath) -> Binding<Int> {
        Binding(get: { c.year },
                set: { epochDay = math.epochDay(for: CalendarComponents(year: $0, monthIndex: c.monthIndex, day: c.day)) })
    }

    private func monthBinding(_ c: CalendarComponents, math: CalendarMath) -> Binding<Int> {
        Binding(get: { c.monthIndex },
                set: { epochDay = math.epochDay(for: CalendarComponents(year: c.year, monthIndex: $0, day: c.day)) })
    }

    private func dayBinding(_ c: CalendarComponents, math: CalendarMath) -> Binding<Int> {
        Binding(get: { c.day },
                set: { epochDay = math.epochDay(for: CalendarComponents(year: c.year, monthIndex: c.monthIndex, day: $0)) })
    }
}

// MARK: - Event pickers

struct EventEntityPickerSheet: View {
    @Bindable var event: CalendarEvent
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List(candidates, id: \.id) { entity in
                Button {
                    modelContext.performUndoable("Link Entity") {
                        event.linkEntity(entity, role: .present)
                        event.touch()
                    }
                } label: {
                    HStack {
                        Text(entity.name)
                        Spacer()
                        if event.linkedEntities.contains(where: { $0.id == entity.id }) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            .searchable(text: $searchText)
            .navigationTitle("Link Entities")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }

    private var candidates: [EntityInstance] {
        campaign.allEntityInstances
            .filter { !$0.isArchived }
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
    }
}

struct EventThreadPickerSheet: View {
    @Bindable var event: CalendarEvent
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(campaign.allThreads.filter { !$0.isArchived }, id: \.id) { thread in
                Button {
                    modelContext.performUndoable("Link Thread") {
                        event.linkThread(thread)
                        event.touch()
                    }
                } label: {
                    HStack {
                        Text(thread.name)
                        Spacer()
                        if event.linkedThreads.contains(where: { $0.id == thread.id }) {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            .navigationTitle("Link Threads")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }
}
