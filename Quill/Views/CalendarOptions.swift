import SwiftData
import SwiftUI

/// Whether some years have an extra day, and where it goes.
struct LeapYearRows: View {
    let calendar: CalendarSystem
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Toggle("Leap years", isOn: isOn).disabled(calendar.months.isEmpty)
        if let rule = calendar.leapYears {
            Stepper("Every \(rule.every) years", value: value(\.every, of: rule), in: LeapYears.limits)
            Picker("Extra day in", selection: value(\.monthID, of: rule)) {
                ForEach(calendar.months) { Text($0.name).tag($0.id) }
            }
            Toggle(isOn: value(\.skipsCenturies, of: rule)) {
                Text("Skip years ending in 00")
                Text("Except every 400 years, as January to December does.")
            }
            if let next = calendar.math.nextLeapYear(from: thisYear) {
                LabeledContent("Next leap year", value: String(next))
            }
        }
    }

    private var thisYear: Int { calendar.math.components(forEpochDay: calendar.currentEpochDay).year }

    private var isOn: Binding<Bool> {
        Binding(get: { calendar.leapYears != nil }, set: { isOn in
            modelContext.performUndoable(isOn ? "Add Leap Years" : "Remove Leap Years") {
                calendar.leapYears = isOn ? calendar.usualLeapYears : nil
            }
        })
    }

    private func value<Value>(_ keyPath: WritableKeyPath<LeapYears, Value>, of rule: LeapYears) -> Binding<Value> {
        Binding(get: { rule[keyPath: keyPath] }, set: { new in
            modelContext.performUndoable("Change Leap Years") { calendar.leapYears?[keyPath: keyPath] = new }
        })
    }
}

/// The moons in the sky, if the GM follows any.
struct MoonSection: View {
    let calendar: CalendarSystem
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let moons = calendar.moons
        Section {
            ForEach(moons) { moon in
                // The rows look alike, so VoiceOver says whose they are, after
                // each row's own label.
                let owner = moons.count > 1 ? moon.name : ""
                HStack {
                    NameField(name: moon.name, kind: "Moon") { name in edit(moon) { $0.name = name } }
                    RemoveButton(name: moon.name) {
                        modelContext.performUndoable("Remove Moon") { calendar.moons.removeAll { $0.id == moon.id } }
                    }
                }
                NumberField(label: "Days from new moon to new moon", number: moon.cycle, format: Self.cycleFormat,
                            limits: Moon.cycleLimits, width: 96, action: "Change Moon") { days in
                    edit(moon) { $0.setCycle(days, keeping: calendar.currentEpochDay) }
                }
                .accessibilityLabel(owner)
                .fieldLabel("Days from new moon to new moon")
                Picker("Phase today", selection: phase(of: moon)) {
                    ForEach(Moon.Phase.allCases) { Label($0.name, systemImage: $0.systemImage).tag($0) }
                }
                .accessibilityLabel(owner)
                .accessibilityValue(moon.phase(on: calendar.currentEpochDay).name)
            }
            Button("Add Moon", systemImage: "plus") {
                modelContext.performUndoable("Add Moon") { calendar.moons.append(calendar.usualMoon) }
            }
        } header: {
            Text("Moons")
        } footer: {
            Text("Phases appear on the Calendar and Table screens. Players see today's phase when you show them the date.")
        }
    }

    private func edit(_ moon: Moon, _ body: (inout Moon) -> Void) {
        if let index = calendar.moons.firstIndex(where: { $0.id == moon.id }) { body(&calendar.moons[index]) }
    }

    private static let cycleFormat = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...6))

    private func phase(of moon: Moon) -> Binding<Moon.Phase> {
        Binding(get: { moon.phase(on: calendar.currentEpochDay) }, set: { phase in
            modelContext.performUndoable("Change Moon") { edit(moon) { $0.set(phase, on: calendar.currentEpochDay) } }
        })
    }
}

/// The weekday, and each moon's phase, under a date.
struct DayDetails: View {
    let day: Int
    let calendar: CalendarSystem

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let weekday = calendar.math.weekdayName(forEpochDay: day) { Text(weekday) }
            ForEach(calendar.moons.sightings(on: day)) {
                Label($0.name, systemImage: $0.phase.systemImage).labelStyle(.phase)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

/// Keeps the picture as close to its words as they are to each other.
private struct PhaseLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.accessibilityHidden(true)
            configuration.title
        }
    }
}

private extension LabelStyle where Self == PhaseLabelStyle {
    static var phase: PhaseLabelStyle { PhaseLabelStyle() }
}
