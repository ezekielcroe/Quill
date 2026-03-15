import SwiftUI
import SwiftData

struct EventEditorView: View {
    @Bindable var campaign: Campaign
    let calendarSystem: CalendarSystem
    let event: CalendarEvent?
    var defaultDate: CalendarDate? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var category: EventCategory = .narrative
    @State private var startYear: Int = 1
    @State private var startMonthIndex: Int = 0
    @State private var startDay: Int = 1
    @State private var hasEndDate = false
    @State private var endYear: Int = 1
    @State private var endMonthIndex: Int = 0
    @State private var endDay: Int = 1
    @State private var selectedEntityIDs: Set<UUID> = []
    @State private var selectedClockID: UUID?

    private var isEditing: Bool { event != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Event Name", text: $name)
                    Picker("Category", selection: $category) {
                        ForEach(EventCategory.allCases) { cat in
                            Text(cat.displayName).tag(cat)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Date") {
                    datePickers(year: $startYear, monthIndex: $startMonthIndex, day: $startDay, label: hasEndDate ? "Start" : "Date")
                    Toggle("Date Range", isOn: $hasEndDate)
                    if hasEndDate {
                        datePickers(year: $endYear, monthIndex: $endMonthIndex, day: $endDay, label: "End")
                    }
                }

                Section("Description") {
                    TextField("What happened...", text: $description, axis: .vertical)
                        .lineLimit(3...12)
                }

                Section("Entity References") {
                    if campaign.allEntityInstances.isEmpty {
                        Text("No entities to reference.").foregroundStyle(.secondary)
                    } else {
                        ForEach(campaign.allEntityInstances.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })) { entity in
                            Toggle(isOn: Binding(
                                get: { selectedEntityIDs.contains(entity.id) },
                                set: { if $0 { selectedEntityIDs.insert(entity.id) } else { selectedEntityIDs.remove(entity.id) } }
                            )) {
                                HStack {
                                    Text(entity.name)
                                    if entity.isRetired { Text("(retired)").font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                }

                Section("Associated Clock") {
                    Picker("Clock", selection: $selectedClockID) {
                        Text("None").tag(UUID?.none)
                        ForEach(campaign.allClocks.sorted(by: { $0.name < $1.name })) { clock in
                            HStack {
                                Text(clock.name)
                                Text("(\(clock.filledSegments)/\(clock.totalSegments))").foregroundStyle(.secondary)
                            }
                            .tag(UUID?.some(clock.id))
                        }
                    }
                }

                if isEditing {
                    Section {
                        Button(role: .destructive) {
                            if let event { modelContext.delete(event) }
                            dismiss()
                        } label: {
                            Label("Delete Event", systemImage: "trash").foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Event" : "New Event")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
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

    @ViewBuilder
    private func datePickers(year: Binding<Int>, monthIndex: Binding<Int>, day: Binding<Int>, label: String) -> some View {
        let months = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }
        let currentMonth = months[safe: monthIndex.wrappedValue]
        let maxDay = currentMonth?.dayCount ?? 30
        LabeledContent(label) {
            HStack(spacing: 8) {
                Picker("Month", selection: monthIndex) {
                    ForEach(months.indices, id: \.self) { index in Text(months[index].name).tag(index) }
                }.frame(minWidth: 120)
                Stepper("Day \(day.wrappedValue)", value: day, in: 1...maxDay).frame(minWidth: 100)
                Stepper("Yr \(year.wrappedValue)", value: year).frame(minWidth: 80)
            }
        }
    }

    private func loadExisting() {
        if let event {
            name = event.name
            description = event.eventDescription
            category = event.category
            selectedEntityIDs = Set(event.entityReferenceIDs)
            selectedClockID = event.associatedClockID
            if let start = event.startDate { startYear = start.year; startMonthIndex = start.monthIndex; startDay = start.day }
            if let end = event.endDate { hasEndDate = true; endYear = end.year; endMonthIndex = end.monthIndex; endDay = end.day }
        } else {
            // Use defaultDate if provided (e.g. from calendar day inspector), otherwise current campaign date
            let date = defaultDate ?? calendarSystem.currentDate
            if let d = date {
                startYear = d.year; startMonthIndex = d.monthIndex; startDay = d.day
                endYear = d.year; endMonthIndex = d.monthIndex; endDay = d.day
            }
        }
    }

    private func save() {
        let target: CalendarEvent
        if let event { target = event } else {
            target = CalendarEvent(name: name); target.campaign = campaign; modelContext.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.eventDescription = description
        target.category = category
        target.startDate = CalendarDate(year: startYear, monthIndex: startMonthIndex, day: startDay)
        target.endDate = hasEndDate ? CalendarDate(year: endYear, monthIndex: endMonthIndex, day: endDay) : nil
        target.entityReferenceIDs = Array(selectedEntityIDs)
        target.associatedClockID = selectedClockID
        target.sortOrder = isEditing ? target.sortOrder : campaign.allEvents.count
        campaign.modifiedAt = Date()
        dismiss()
    }
}
