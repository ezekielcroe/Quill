import SwiftData
import SwiftUI

/// The months, weekdays and years of a campaign's calendar, in Settings.
struct CalendarStructureEditor: View {
    let calendar: CalendarSystem
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section {
            YearField(label: "First year", year: calendar.startingYear, action: "Change First Year", save: calendar.setStartingYear)
                .fieldLabel("First year")
            if !calendar.weekDays.isEmpty {
                Picker("First year starts on", selection: firstWeekday) {
                    ForEach(Array(calendar.weekDays.enumerated()), id: \.element.id) { Text($1.name).tag($0) }
                }
            }
            HeldField(text: calendar.epochName, action: "Change Era", tidy: \.trimmed) { calendar.set(\.epochName, to: $0) } field: {
                TextField("Era", text: $0, prompt: Text("Such as AD"))
            }
            .fieldLabel("Era")
            DisclosureGroup("Months (\(calendar.months.count))") {
                ForEach(calendar.months) { month in
                    HStack {
                        NameField(name: month.name, kind: "Month") { name in edit(month) { $0.name = name } }
                        Stepper("\(month.dayCount) days", value: dayCount(of: month), in: 1...100).fixedSize()
                        RemoveButton(name: month.name) {
                            change("Remove Month") { calendar.removeMonth(month) }
                        }
                    }
                }
                Button("Add Month", systemImage: "plus") {
                    change("Add Month") {
                        let last = calendar.months.last?.sortOrder ?? -1
                        calendar.months.append(CalendarMonth(name: "Month \(calendar.months.count + 1)", dayCount: 30, sortOrder: last + 1))
                    }
                }
            }
            DisclosureGroup("Weekdays (\(calendar.weekDays.count))") {
                ForEach(calendar.weekDays) { day in
                    HStack {
                        NameField(name: day.name, kind: "Weekday") { name in edit(day) { $0.name = name } }
                        RemoveButton(name: day.name) {
                            change("Remove Weekday") { calendar.removeWeekday(day) }
                        }
                    }
                }
                Button("Add Weekday", systemImage: "plus") {
                    change("Add Weekday") {
                        let last = calendar.weekDays.last?.sortOrder ?? -1
                        calendar.weekDays.append(WeekDay(name: WeekDay.numbered(calendar.weekDays.count), sortOrder: last + 1))
                    }
                }
            }
            LeapYearRows(calendar: calendar)
        } header: {
            Text("Calendar")
        } footer: {
            Text("If you change this later, events stay the same number of days apart and their dates update to match.")
        }
        MoonSection(calendar: calendar)
    }

    private func change(_ action: String, _ body: () -> Void) {
        modelContext.performUndoable(action, body)
    }

    private func edit(_ month: CalendarMonth, _ body: (inout CalendarMonth) -> Void) {
        if let index = calendar.months.firstIndex(where: { $0.id == month.id }) { body(&calendar.months[index]) }
    }

    private func edit(_ day: WeekDay, _ body: (inout WeekDay) -> Void) {
        if let index = calendar.weekDays.firstIndex(where: { $0.id == day.id }) { body(&calendar.weekDays[index]) }
    }

    private func dayCount(of month: CalendarMonth) -> Binding<Int> {
        Binding(get: { month.dayCount }, set: { days in
            change("Change Month") { edit(month) { $0.dayCount = days } }
        })
    }

    private var firstWeekday: Binding<Int> {
        Binding(get: { calendar.math.weekdayIndex(forEpochDay: 0) ?? 0 }, set: { index in
            change("Change First Weekday") { calendar.firstWeekday = index }
        })
    }
}

struct RemoveButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button("Remove \(name)", systemImage: "minus.circle", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .rowTapTarget()
    }
}
