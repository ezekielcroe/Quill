import SwiftData
import SwiftUI

struct CalendarView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @State private var viewedMonth: CalendarComponents?
    @State private var selectedDay: Int?
    @State private var isAddingEvent = false
    @State private var isShowingArchived = false

    var body: some View {
        Form {
            if let calendar = campaign.calendarSystem, calendar.math.isValid {
                let month = calendar.math.month(viewedMonth ?? calendar.math.components(forEpochDay: calendar.currentEpochDay))
                Section {
                    MonthHeader(month: month, math: calendar.math) { viewedMonth = $0 } onToday: {
                        viewedMonth = nil
                        selectedDay = calendar.currentEpochDay
                    }
                    MonthGrid(month: month, calendar: calendar, events: datedEvents, selectedDay: $selectedDay)
                }
                let day = selectedDay ?? calendar.currentEpochDay
                DaySection(day: day, calendar: calendar, campaign: campaign,
                           events: datedEvents.filter { $0.happens(on: day) })
            } else {
                EmptyHint(icon: "calendar.badge.exclamationmark", title: "No months yet",
                          message: "Give your calendar some months in Settings, and events can have dates.") {
                    Button("Open Settings") { router.root = .settings }
                }
            }
            EventSection(title: "No date", events: events.filter { !$0.isArchived && $0.startEpochDay == nil }, campaign: campaign)
            if isShowingArchived {
                EventSection(title: "Archived", events: events.filter(\.isArchived), campaign: campaign)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Calendar")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Event", systemImage: "plus") { isAddingEvent = true }
            }
            ToolbarItem(placement: .secondaryAction) {
                Toggle("Show Archived", systemImage: "archivebox", isOn: $isShowingArchived)
            }
        }
        .sheet(isPresented: $isAddingEvent) {
            NewEventSheet(campaign: campaign, day: dayForNewEvent) {
                router.open(.event($0.id))
            }
        }
    }

    /// Nil until the calendar has months to put a date in.
    private var dayForNewEvent: Int? {
        guard let calendar = campaign.calendarSystem, calendar.math.isValid else { return nil }
        return selectedDay ?? calendar.currentEpochDay
    }

    private var events: [CalendarEvent] { campaign.allEvents.inOrder }
    private var datedEvents: [CalendarEvent] { events.filter { !$0.isArchived && $0.startEpochDay != nil } }
}

// MARK: - Month

private struct MonthHeader: View {
    let month: CalendarComponents
    let math: CalendarMath
    let onMove: (CalendarComponents) -> Void
    let onToday: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(math.months[month.monthIndex].name), Year \(String(month.year))")
                .font(.title2.weight(.semibold))
            Spacer()
            Button("Previous Month", systemImage: "chevron.backward") { onMove(math.month(month, movedBy: -1)) }
                .labelStyle(.iconOnly).tapTarget()
            Button("Today", action: onToday).tapTarget()
            Button("Next Month", systemImage: "chevron.forward") { onMove(math.month(month, movedBy: 1)) }
                .labelStyle(.iconOnly).tapTarget()
        }
        .buttonStyle(.borderless)
    }
}

private struct MonthGrid: View {
    let month: CalendarComponents
    let calendar: CalendarSystem
    let events: [CalendarEvent]
    @Binding var selectedDay: Int?

    @Environment(\.dynamicTypeSize) private var textSize

    /// One for each weekday, or seven if the calendar has none.
    private var columnCount: Int { calendar.weekDays.isEmpty ? 7 : calendar.weekDays.count }

    var body: some View {
        let math = calendar.math
        let moons = calendar.moons
        let isTight = textSize.isAccessibilitySize || columnCount > 8
        let first = math.epochDay(for: CalendarComponents(year: month.year, monthIndex: month.monthIndex, day: 1))
        let blanks = math.weekdayIndex(forEpochDay: first) ?? 0
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 4), count: columnCount), spacing: 4) {
            ForEach(math.weekDays) { day in
                Text(day.name.prefix(3))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityLabel(day.name)
            }
            // Negative IDs keep blanks from colliding with days.
            ForEach(-blanks..<0, id: \.self) { _ in Color.clear.frame(height: 48) }
            ForEach(first..<(first + math.dayCount(ofMonth: month.monthIndex, year: month.year)), id: \.self) { day in
                DayCell(number: day - first + 1, label: math.displayString(forEpochDay: day, epochName: calendar.epochName),
                        moons: moons.sightings(on: day).filter { $0.phase == .new || $0.phase == .full },
                        events: events.filter { $0.happens(on: day) },
                        isTight: isTight, isToday: calendar.currentEpochDay == day, isSelected: selectedDay == day) {
                    selectedDay = day
                }
            }
        }
    }
}

private struct DayCell: View {
    let number: Int
    let label: String
    /// New and full moons. The other phases would crowd the month.
    let moons: [MoonSighting]
    let events: [CalendarEvent]
    /// No room for the moons beside the number, so they go below it.
    let isTight: Bool
    let isToday: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 4) {
                Text("\(number)").fontWeight(isToday ? .semibold : .regular)
                HStack(spacing: 2) {
                    if isTight { moonMarks }
                    ForEach(events.prefix(3)) { event in
                        Circle().fill(event.tags?.first?.color.color ?? .secondary).frame(width: 6, height: 6)
                    }
                }
                .frame(height: isTight ? 12 : 6)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 8))
            .overlay(alignment: .topTrailing) {
                if !isTight { VStack(spacing: 2) { moonMarks }.padding(4) }
            }
            .overlay { RoundedRectangle(cornerRadius: 8).stroke(.tint, lineWidth: isToday ? 1.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue((moons.map(\.name) + events.map(\.name)).formatted(.list(type: .and)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// These keep their size, because larger ones would cover the number.
    private var moonMarks: some View {
        ForEach(moons.prefix(2)) { Image(systemName: $0.phase.systemImage) }
            .font(.caption)
            .foregroundStyle(.secondary)
            .dynamicTypeSize(.large)
    }
}

// MARK: - Day

private struct DaySection: View {
    let day: Int
    let calendar: CalendarSystem
    let campaign: Campaign
    let events: [CalendarEvent]

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(calendar.displayString(forEpochDay: day)).font(.headline)
                    DayDetails(day: day, calendar: calendar)
                }
                Spacer()
                if calendar.currentEpochDay == day {
                    Text("Today").foregroundStyle(.secondary)
                } else {
                    Button("Set as Today") {
                        modelContext.performUndoable("Change Today's Date") { calendar.currentEpochDay = day }
                    }
                    .buttonStyle(.borderless)
                    .tapTarget()
                }
            }
            if events.isEmpty { Text("Nothing on this day").foregroundStyle(.secondary) }
            ForEach(events) { EventRow(event: $0, campaign: campaign) }
        }
    }
}

private struct EventSection: View {
    let title: String
    let events: [CalendarEvent]
    let campaign: Campaign

    var body: some View {
        if !events.isEmpty {
            Section(title) {
                ForEach(events) { EventRow(event: $0, campaign: campaign) }
            }
        }
    }
}
