import SwiftData
import SwiftUI

// MARK: - New

struct NewEventSheet: View {
    let campaign: Campaign
    let day: Int?
    let onCreate: (CalendarEvent) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isNaming: Bool
    @State private var isDated = true

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .focused($isNaming)
                    .onAppear { isNaming = true }
                if let day, let calendar = campaign.calendarSystem {
                    Toggle(isOn: $isDated) {
                        Text("On the calendar")
                        Text(calendar.displayString(forEpochDay: day))
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Event")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: create).disabled(trimmed.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium])
        #else
        .frame(minWidth: 380, minHeight: 220)
        #endif
    }

    private func create() {
        let event = CalendarEvent(name: trimmed, startEpochDay: isDated ? day : nil)
        modelContext.performUndoable("Add Event") {
            modelContext.insert(event)
            event.campaign = campaign
        }
        dismiss()
        onCreate(event)
    }
}

// MARK: - Row

struct EventRow: View {
    let event: CalendarEvent
    let campaign: Campaign

    var body: some View {
        NavigationLink(value: Destination.event(event.id)) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name)
                    if event.tags?.isEmpty == false { TagNames(tags: event.tags ?? []) }
                }
                Spacer()
                AudienceLabel(audience: event.audience, campaign: campaign)
            }
        }
        .recordMenu(for: event)
    }
}

// MARK: - Detail

struct EventDetailView: View {
    let event: CalendarEvent
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Form {
            Section { RecordHeader(record: event, campaign: campaign) }
            EventDatesSection(event: event, calendar: campaign.calendarSystem)
            RecordTextSection(record: event)
            LinkedRecordsSection(linked: (event.threads ?? []).inOrder,
                                 candidates: campaign.allThreads.inOrder,
                                 campaign: campaign) { thread in
                modelContext.performUndoable("Change Threads") { event.toggleLink(to: thread) }
            }
            HandoutsSection(handouts: event.handouts, owner: .event(event), campaign: campaign)
            NotesSection(item: event, campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle(event.name)
    }
}

private struct EventDatesSection: View {
    let event: CalendarEvent
    let calendar: CalendarSystem?

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section("Date") {
            if let calendar, calendar.math.isValid {
                EpochDayPicker(label: "Starts", epochDay: start, calendar: calendar)
                if event.startEpochDay != nil {
                    EpochDayPicker(label: "Ends", epochDay: end, calendar: calendar)
                }
            } else {
                Text("Add months to the calendar in Settings to give events a date.").foregroundStyle(.secondary)
            }
        }
    }

    private var start: Binding<Int?> {
        Binding(get: { event.startEpochDay }, set: { day in
            change {
                event.startEpochDay = day
                event.endEpochDay = day.flatMap { day in event.endEpochDay.map { max($0, day) } }
            }
        })
    }

    private var end: Binding<Int?> {
        Binding(get: { event.endEpochDay }, set: { day in
            change { event.endEpochDay = day.map { max($0, event.startEpochDay ?? $0) } }
        })
    }

    private func change(_ body: () -> Void) {
        modelContext.performUndoable("Change Event Date") {
            body()
            event.touch()
        }
    }
}

// MARK: - Choosing a day

/// Year, month and day controls for one date, which can also be removed.
struct EpochDayPicker: View {
    let label: String
    @Binding var epochDay: Int?
    let calendar: CalendarSystem

    var body: some View {
        if let day = epochDay {
            let math = calendar.math
            let parts = math.components(forEpochDay: day)
            LabeledContent(label) {
                HStack(spacing: 4) {
                    Picker("Day", selection: part(\.day, of: parts)) {
                        ForEach(1...math.months[parts.monthIndex].dayCount, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Month", selection: part(\.monthIndex, of: parts)) {
                        ForEach(Array(math.months.enumerated()), id: \.element.id) { index, month in
                            Text(month.name).tag(index)
                        }
                    }
                    YearField(label: "Year", year: part(\.year, of: parts))
                    Button("Remove Date", systemImage: "xmark.circle") { epochDay = nil }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .tapTarget()
                }
                .labelsHidden()
                .fixedSize()
                .frame(height: 24)
            }
        } else {
            LabeledContent(label) {
                Button("Add Date") { epochDay = calendar.currentEpochDay }.buttonStyle(.borderless)
            }
        }
    }

    private func part(_ keyPath: WritableKeyPath<CalendarComponents, Int>, of parts: CalendarComponents) -> Binding<Int> {
        Binding(get: { parts[keyPath: keyPath] }, set: { value in
            var changed = parts
            changed[keyPath: keyPath] = value
            epochDay = calendar.math.epochDay(for: changed)
        })
    }
}

/// A typed year. The limits keep a slip of the finger from overflowing the
/// conversion to days.
struct YearField: View {
    let label: String
    @Binding var year: Int

    var body: some View {
        TextField(label, value: Binding(get: { year }, set: { year = min(max($0, -99_999), 99_999) }),
                  format: .number.grouping(.never))
            .multilineTextAlignment(.trailing)
            .frame(width: 64)
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            #endif
    }
}
