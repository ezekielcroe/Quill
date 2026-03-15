import SwiftUI
import SwiftData

// MARK: - Calendar Setup

struct CalendarSetupView: View {
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var epochName: String = ""
    @State private var startingYear: Int = 1
    @State private var months: [CalendarMonth] = []
    @State private var weekDays: [WeekDay] = []
    @State private var newMonthName = ""
    @State private var newMonthDays = 30
    @State private var newWeekDayName = ""
    @State private var usePreset = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Epoch") {
                    TextField("Epoch Name (e.g. AD, AE, Year)", text: $epochName)
                    Stepper("Starting Year: \(startingYear)", value: $startingYear)
                }

                Section {
                    Button("Use Gregorian Preset") {
                        applyGregorianPreset()
                    }
                }

                Section("Months") {
                    ForEach(months.sorted(by: { $0.sortOrder < $1.sortOrder })) { month in
                        HStack {
                            Text(month.name)
                            Spacer()
                            Text("\(month.dayCount) days")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: deleteMonths)
                    .onMove(perform: moveMonths)

                    HStack {
                        TextField("Month name", text: $newMonthName)
                        Stepper("\(newMonthDays)d", value: $newMonthDays, in: 1...100)
                            .frame(width: 120)
                        Button {
                            addMonth()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .disabled(newMonthName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section("Week Days") {
                    ForEach(weekDays.sorted(by: { $0.sortOrder < $1.sortOrder })) { day in
                        Text(day.name)
                    }
                    .onDelete(perform: deleteWeekDays)
                    .onMove(perform: moveWeekDays)

                    HStack {
                        TextField("Day name", text: $newWeekDayName)
                        Button {
                            addWeekDay()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                        }
                        .disabled(newWeekDayName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section("Summary") {
                    if !months.isEmpty {
                        let totalDays = months.reduce(0) { $0 + $1.dayCount }
                        LabeledContent("Days per year", value: "\(totalDays)")
                        LabeledContent("Months", value: "\(months.count)")
                    }
                    if !weekDays.isEmpty {
                        LabeledContent("Week length", value: "\(weekDays.count) days")
                    }
                }
            }
            .navigationTitle("Calendar Setup")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(months.isEmpty)
                }
            }
            .onAppear { loadExisting() }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 450)
        #endif
    }

    private func loadExisting() {
        if let cal = campaign.calendarSystem {
            epochName = cal.epochName
            startingYear = cal.startingYear
            months = cal.months
            weekDays = cal.weekDays
        }
    }

    private func addMonth() {
        let month = CalendarMonth(
            name: newMonthName.trimmingCharacters(in: .whitespaces),
            dayCount: newMonthDays,
            sortOrder: months.count
        )
        months.append(month)
        newMonthName = ""
        newMonthDays = 30
    }

    private func addWeekDay() {
        let day = WeekDay(
            name: newWeekDayName.trimmingCharacters(in: .whitespaces),
            sortOrder: weekDays.count
        )
        weekDays.append(day)
        newWeekDayName = ""
    }

    private func deleteMonths(at offsets: IndexSet) {
        let sorted = months.sorted { $0.sortOrder < $1.sortOrder }
        let idsToRemove = offsets.map { sorted[$0].id }
        months.removeAll { idsToRemove.contains($0.id) }
        reindexMonths()
    }

    private func moveMonths(from source: IndexSet, to destination: Int) {
        var sorted = months.sorted { $0.sortOrder < $1.sortOrder }
        sorted.move(fromOffsets: source, toOffset: destination)
        months = sorted.enumerated().map { index, m in
            CalendarMonth(id: m.id, name: m.name, dayCount: m.dayCount, sortOrder: index)
        }
    }

    private func deleteWeekDays(at offsets: IndexSet) {
        let sorted = weekDays.sorted { $0.sortOrder < $1.sortOrder }
        let idsToRemove = offsets.map { sorted[$0].id }
        weekDays.removeAll { idsToRemove.contains($0.id) }
        reindexWeekDays()
    }

    private func moveWeekDays(from source: IndexSet, to destination: Int) {
        var sorted = weekDays.sorted { $0.sortOrder < $1.sortOrder }
        sorted.move(fromOffsets: source, toOffset: destination)
        weekDays = sorted.enumerated().map { index, d in
            WeekDay(id: d.id, name: d.name, sortOrder: index)
        }
    }

    private func reindexMonths() {
        months = months.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { index, m in
            CalendarMonth(id: m.id, name: m.name, dayCount: m.dayCount, sortOrder: index)
        }
    }

    private func reindexWeekDays() {
        weekDays = weekDays.sorted { $0.sortOrder < $1.sortOrder }.enumerated().map { index, d in
            WeekDay(id: d.id, name: d.name, sortOrder: index)
        }
    }

    private func applyGregorianPreset() {
        epochName = "AD"
        startingYear = 2026
        months = [
            CalendarMonth(name: "January", dayCount: 31, sortOrder: 0),
            CalendarMonth(name: "February", dayCount: 28, sortOrder: 1),
            CalendarMonth(name: "March", dayCount: 31, sortOrder: 2),
            CalendarMonth(name: "April", dayCount: 30, sortOrder: 3),
            CalendarMonth(name: "May", dayCount: 31, sortOrder: 4),
            CalendarMonth(name: "June", dayCount: 30, sortOrder: 5),
            CalendarMonth(name: "July", dayCount: 31, sortOrder: 6),
            CalendarMonth(name: "August", dayCount: 31, sortOrder: 7),
            CalendarMonth(name: "September", dayCount: 30, sortOrder: 8),
            CalendarMonth(name: "October", dayCount: 31, sortOrder: 9),
            CalendarMonth(name: "November", dayCount: 30, sortOrder: 10),
            CalendarMonth(name: "December", dayCount: 31, sortOrder: 11),
        ]
        weekDays = [
            WeekDay(name: "Monday", sortOrder: 0),
            WeekDay(name: "Tuesday", sortOrder: 1),
            WeekDay(name: "Wednesday", sortOrder: 2),
            WeekDay(name: "Thursday", sortOrder: 3),
            WeekDay(name: "Friday", sortOrder: 4),
            WeekDay(name: "Saturday", sortOrder: 5),
            WeekDay(name: "Sunday", sortOrder: 6),
        ]
    }

    private func save() {
        let cal: CalendarSystem
        if let existing = campaign.calendarSystem {
            cal = existing
        } else {
            cal = CalendarSystem()
            cal.campaign = campaign
            campaign.calendarSystem = cal
            modelContext.insert(cal)
        }

        cal.epochName = epochName.isEmpty ? "Year" : epochName
        cal.startingYear = startingYear
        cal.months = months
        cal.weekDays = weekDays

        if cal.currentDate == nil {
            cal.currentDate = CalendarDate(year: startingYear, monthIndex: 0, day: 1)
        }

        campaign.modifiedAt = Date()
        dismiss()
    }
}
