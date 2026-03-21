import SwiftUI
import SwiftData

struct EventEditorView: View {
    @Bindable var campaign: Campaign
    let calendarSystem: CalendarSystem
    let event: CalendarEvent?
    var defaultDate: CalendarDate? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    // MARK: - Form State

    @State private var name = ""
    @State private var description = ""
    @State private var selectedEventTypeID: UUID?
    @State private var startYear: Int = 1
    @State private var startMonthIndex: Int = 0
    @State private var startDay: Int = 1
    @State private var hasEndDate = false
    @State private var endYear: Int = 1
    @State private var endMonthIndex: Int = 0
    @State private var endDay: Int = 1
    @State private var selectedEntityIDs: Set<UUID> = []
    @State private var selectedClockID: UUID?

    // MARK: - Inline Clock Creation State

    @State private var showingNewClock = false
    @State private var newClockName = ""
    @State private var newClockDescription = ""
    @State private var newClockSegments = 4

    private var isEditing: Bool { event != nil }
    private let commonSegments = [4, 6, 8, 10, 12]

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Form {
                identitySection
                dateSection
                descriptionSection
                entityReferencesSection
                clockSection

                if isEditing {
                    deleteSection
                }
            }
            .navigationTitle(isEditing ? "Edit Event" : "New Event")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Create") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { loadExisting() }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 500)
        #endif
    }

    // MARK: - Identity

    @ViewBuilder
    private var identitySection: some View {
        Section {
            TextField("Event Name", text: $name)

            Picker("Type", selection: $selectedEventTypeID) {
                Text("None").tag(UUID?.none)
                ForEach(campaign.sortedEventTypes) { eventType in
                    Label {
                        Text(eventType.name)
                    } icon: {
                        Image(systemName: eventType.iconName)
                            .foregroundStyle(Color(hex: eventType.colorHex))
                    }
                    .tag(UUID?.some(eventType.id))
                }
            }
        }
    }

    // MARK: - Date

    @ViewBuilder
    private var dateSection: some View {
        Section("Date") {
            datePickers(year: $startYear, monthIndex: $startMonthIndex, day: $startDay, label: hasEndDate ? "Start" : "Date")
            Toggle("Date Range", isOn: $hasEndDate)
            if hasEndDate {
                datePickers(year: $endYear, monthIndex: $endMonthIndex, day: $endDay, label: "End")
            }
        }
    }

    // MARK: - Description

    @ViewBuilder
    private var descriptionSection: some View {
        Section("Description") {
            TextField("What happened...", text: $description, axis: .vertical)
                .lineLimit(3...12)
        }
    }

    // MARK: - Entity References

    @ViewBuilder
    private var entityReferencesSection: some View {
        Section("Entity References") {
            if campaign.allEntityInstances.isEmpty {
                Text("No entities to reference.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(sortedEntities) { entity in
                    Toggle(isOn: entityBinding(for: entity.id)) {
                        HStack {
                            Text(entity.name)
                            if entity.isRetired {
                                Text("(retired)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var sortedEntities: [EntityInstance] {
        campaign.allEntityInstances.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func entityBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { selectedEntityIDs.contains(id) },
            set: { isOn in
                if isOn { selectedEntityIDs.insert(id) }
                else { selectedEntityIDs.remove(id) }
            }
        )
    }

    // MARK: - Associated Clock

    @ViewBuilder
    private var clockSection: some View {
        Section("Associated Clock") {
            clockPicker
            inlineClockCreator
            selectedClockPreview
        }
    }

    @ViewBuilder
    private var clockPicker: some View {
        Picker("Clock", selection: $selectedClockID) {
            Text("None").tag(UUID?.none)
            ForEach(campaign.allClocks.sorted(by: { $0.name < $1.name })) { clock in
                HStack {
                    Text(clock.name)
                    Text("(\(clock.filledCount)/\(clock.totalSegments))")
                        .foregroundStyle(.secondary)
                }
                .tag(UUID?.some(clock.id))
            }
        }
    }

    @ViewBuilder
    private var inlineClockCreator: some View {
        DisclosureGroup(isExpanded: $showingNewClock) {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Clock Name", text: $newClockName)

                TextField("Description (optional)", text: $newClockDescription, axis: .vertical)
                    .lineLimit(2...3)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Segments")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        ForEach(commonSegments, id: \.self) { count in
                            Button {
                                newClockSegments = count
                            } label: {
                                Text("\(count)")
                                    .font(.subheadline.weight(.medium))
                                    .frame(width: 36, height: 36)
                                    .background(newClockSegments == count ? Color.accentColor : Color.accentColor.opacity(0.1))
                                    .foregroundStyle(newClockSegments == count ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }

                        Stepper("\(newClockSegments)", value: $newClockSegments, in: 1...20)
                            .labelsHidden()
                            .frame(maxWidth: 80)
                    }
                }

                HStack {
                    ClockFace(filled: 0, total: newClockSegments, size: 48)
                    Spacer()
                    Button { createInlineClock() } label: {
                        Label("Add Clock", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(newClockName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(.vertical, 4)
        } label: {
            Label("Create New Clock", systemImage: "plus.circle")
                .foregroundStyle(.accent)
        }
    }

    @ViewBuilder
    private var selectedClockPreview: some View {
        if let id = selectedClockID,
           let clock = campaign.allClocks.first(where: { $0.id == id }) {
            HStack(spacing: 8) {
                ClockFace(fills: clock.segmentFills, total: clock.totalSegments, size: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text(clock.name)
                        .font(.caption.weight(.medium))
                    Text("\(clock.filledCount)/\(clock.totalSegments) segments")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button(role: .destructive) {
                    selectedClockID = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 4)
        }
    }

    // MARK: - Delete

    @ViewBuilder
    private var deleteSection: some View {
        Section {
            Button(role: .destructive) {
                if let event { modelContext.delete(event) }
                dismiss()
            } label: {
                Label("Delete Event", systemImage: "trash")
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - Inline Clock Creation

    private func createInlineClock() {
        let trimmedName = newClockName.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty else { return }

        let clock = Clock(name: trimmedName, segments: newClockSegments, description: newClockDescription)
        clock.sortOrder = campaign.allClocks.count
        clock.campaign = campaign
        modelContext.insert(clock)

        selectedClockID = clock.id

        newClockName = ""
        newClockDescription = ""
        newClockSegments = 4
        showingNewClock = false
    }

    // MARK: - Date Pickers

    @ViewBuilder
    private func datePickers(year: Binding<Int>, monthIndex: Binding<Int>, day: Binding<Int>, label: String) -> some View {
        let months = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }
        let currentMonth = months[safe: monthIndex.wrappedValue]
        let maxDay = currentMonth?.dayCount ?? 30

        LabeledContent(label) {
            HStack(spacing: 8) {
                Picker("Month", selection: monthIndex) {
                    ForEach(months.indices, id: \.self) { index in
                        Text(months[index].name).tag(index)
                    }
                }
                .frame(minWidth: 120)

                Stepper("Day \(day.wrappedValue)", value: day, in: 1...maxDay)
                    .frame(minWidth: 100)

                Stepper("Yr \(year.wrappedValue)", value: year)
                    .frame(minWidth: 80)
            }
        }
    }

    // MARK: - Load Existing

    private func loadExisting() {
        if let event {
            name = event.name
            description = event.eventDescription
            selectedEventTypeID = event.eventTypeID

            // Legacy migration: map old category to new event type
            if event.eventTypeID == nil {
                let legacyName = event.category == .session ? "Session" : "Narrative"
                selectedEventTypeID = campaign.allEventTypes.first(where: { $0.name == legacyName })?.id
                    ?? campaign.sortedEventTypes.first?.id
            }

            selectedEntityIDs = Set(event.entityReferenceIDs)
            selectedClockID = event.associatedClockID

            if let start = event.startDate {
                startYear = start.year
                startMonthIndex = start.monthIndex
                startDay = start.day
            }
            if let end = event.endDate {
                hasEndDate = true
                endYear = end.year
                endMonthIndex = end.monthIndex
                endDay = end.day
            }
        } else {
            // Default date from calendar day or current campaign date
            if let d = defaultDate ?? calendarSystem.currentDate {
                startYear = d.year
                startMonthIndex = d.monthIndex
                startDay = d.day
                endYear = d.year
                endMonthIndex = d.monthIndex
                endDay = d.day
            }

            // Default to first event type
            selectedEventTypeID = campaign.sortedEventTypes.first?.id
        }
    }

    // MARK: - Save

    private func save() {
        let target: CalendarEvent
        if let event {
            target = event
        } else {
            target = CalendarEvent(name: name)
            target.campaign = campaign
            modelContext.insert(target)
        }

        target.name = name.trimmingCharacters(in: .whitespaces)
        target.eventDescription = description
        target.eventTypeID = selectedEventTypeID

        // Keep legacy field in sync for backward compat
        if let typeID = selectedEventTypeID,
           let eventType = campaign.allEventTypes.first(where: { $0.id == typeID }) {
            target.categoryRaw = eventType.name.lowercased() == "session" ? "session" : "narrative"
        } else {
            target.categoryRaw = "narrative"
        }

        target.startDate = CalendarDate(year: startYear, monthIndex: startMonthIndex, day: startDay)
        target.endDate = hasEndDate ? CalendarDate(year: endYear, monthIndex: endMonthIndex, day: endDay) : nil
        target.entityReferenceIDs = Array(selectedEntityIDs)
        target.associatedClockID = selectedClockID
        target.sortOrder = isEditing ? target.sortOrder : campaign.allEvents.count
        campaign.modifiedAt = Date()

        dismiss()
    }
}
