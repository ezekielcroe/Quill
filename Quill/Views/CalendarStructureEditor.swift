import SwiftData
import SwiftUI

struct CalendarStructureEditor: View {
    @Bindable var calendar: CalendarSystem
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section {
            LabeledContent("First year") {
                YearField(label: "First year", year: $calendar.startingYear).labelsHidden()
            }
            LabeledContent("Era") {
                TextField("Era", text: $calendar.epochName, prompt: Text("Such as AD"))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
            }

            DisclosureGroup("Months (\(calendar.months.count))") {
                ForEach(Array(calendar.months.enumerated()), id: \.element.id) { index, month in
                    HStack {
                        TextField("Name", text: monthNameBinding(index))
                        Stepper("\(month.dayCount) days", value: monthDaysBinding(index), in: 1...100)
                            .fixedSize()
                        Button("Remove", systemImage: "minus.circle") { removeMonth(at: index) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).rowTapTarget()
                    }
                }
                Button("Add Month", systemImage: "plus") { addMonth() }
            }

            DisclosureGroup("Weekdays (\(calendar.weekDays.count))") {
                ForEach(Array(calendar.weekDays.enumerated()), id: \.element.id) { index, _ in
                    HStack {
                        TextField("Name", text: weekdayNameBinding(index))
                        Button("Remove", systemImage: "minus.circle") { removeWeekday(at: index) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless).rowTapTarget()
                    }
                }
                Button("Add Weekday", systemImage: "plus") { addWeekday() }
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("If you change this later, events stay the same number of days apart and their dates update to match.")
        }
    }

    // Months

    private func monthNameBinding(_ index: Int) -> Binding<String> {
        Binding(get: { calendar.months.indices.contains(index) ? calendar.months[index].name : "" },
                set: { new in
                    var months = calendar.months
                    guard months.indices.contains(index) else { return }
                    months[index].name = new
                    calendar.months = months
                })
    }

    private func monthDaysBinding(_ index: Int) -> Binding<Int> {
        Binding(get: { calendar.months.indices.contains(index) ? calendar.months[index].dayCount : 30 },
                set: { new in
                    modelContext.performUndoable("Edit Calendar") {
                        var months = calendar.months
                        guard months.indices.contains(index) else { return }
                        months[index].dayCount = new
                        calendar.months = months
                    }
                })
    }

    private func addMonth() {
        modelContext.performUndoable("Add Month") {
            var months = calendar.months
            months.append(CalendarMonth(name: "Month \(months.count + 1)", dayCount: 30, sortOrder: months.count))
            calendar.months = months
        }
    }

    private func removeMonth(at index: Int) {
        modelContext.performUndoable("Remove Month") {
            var months = calendar.months
            guard months.indices.contains(index) else { return }
            months.remove(at: index)
            for i in months.indices { months[i].sortOrder = i }
            calendar.months = months
        }
    }

    // Weekdays

    private func weekdayNameBinding(_ index: Int) -> Binding<String> {
        Binding(get: { calendar.weekDays.indices.contains(index) ? calendar.weekDays[index].name : "" },
                set: { new in
                    var days = calendar.weekDays
                    guard days.indices.contains(index) else { return }
                    days[index].name = new
                    calendar.weekDays = days
                })
    }

    private func addWeekday() {
        modelContext.performUndoable("Add Weekday") {
            var days = calendar.weekDays
            days.append(WeekDay(name: "Day \(days.count + 1)", sortOrder: days.count))
            calendar.weekDays = days
        }
    }

    private func removeWeekday(at index: Int) {
        modelContext.performUndoable("Remove Weekday") {
            var days = calendar.weekDays
            guard days.indices.contains(index) else { return }
            days.remove(at: index)
            for i in days.indices { days[i].sortOrder = i }
            calendar.weekDays = days
        }
    }
}
