import SwiftUI

/// Which day goes where in a month, and which line each event is drawn on.
struct MonthPlan {
    /// Epoch days, with nothing before the first and after the last.
    let weeks: [[Int?]]

    init(month: CalendarComponents, math: CalendarMath) {
        let columns = Self.columns(of: math)
        let first = math.epochDay(for: CalendarComponents(year: month.year, monthIndex: month.monthIndex, day: 1))
        let blanks = [Int?](repeating: nil, count: math.weekdayIndex(forEpochDay: first) ?? 0)
        var days = blanks + (first..<(first + math.dayCount(ofMonth: month.monthIndex, year: month.year))).map(Optional.some)
        days += [Int?](repeating: nil, count: (columns - days.count % columns) % columns)
        weeks = stride(from: 0, to: days.count, by: columns).map { Array(days[$0..<($0 + columns)]) }
    }

    /// One for each weekday, or seven if the calendar has none.
    static func columns(of math: CalendarMath) -> Int { math.weekDays.isEmpty ? 7 : math.weekDays.count }

    /// Gives every event the highest line that is free for all of its days, so
    /// that it stays on that line from the first day to the last.
    static func lanes(for events: [(id: UUID, days: ClosedRange<Int>)]) -> [UUID: Int] {
        var lastDays: [Int] = []
        var lanes: [UUID: Int] = [:]
        for event in events.sorted(by: { ($0.days.lowerBound, -$0.days.count) < ($1.days.lowerBound, -$1.days.count) }) {
            let lane = lastDays.firstIndex { $0 < event.days.lowerBound } ?? lastDays.count
            if lane == lastDays.count { lastDays.append(event.days.upperBound) } else { lastDays[lane] = event.days.upperBound }
            lanes[event.id] = lane
        }
        return lanes
    }
}

/// A month, under the same sky as the date on the Table screen.
struct MonthCard: View {
    let month: CalendarComponents
    let calendar: CalendarSystem
    let events: [CalendarEvent]
    let isShort: Bool
    @Binding var viewedMonth: CalendarComponents?
    @Binding var selectedDay: Int?

    var body: some View {
        NightCard {
            header.padding(.horizontal, 16).padding(.vertical, isShort ? 8 : 16)
        } content: {
            MonthGrid(month: month, calendar: calendar, events: events, isShort: isShort, selectedDay: $selectedDay)
                .padding(.horizontal, 8)
                .padding(.vertical, isShort ? 0 : 8)
        }
    }

    private var header: some View {
        let math = calendar.math
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(math.months[month.monthIndex].name).font(.story(.title, weight: .semibold))
                Text(calendar.displayString(forYear: month.year)).font(.subheadline).opacity(0.8)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Previous Month", systemImage: "chevron.backward") { viewedMonth = math.month(month, movedBy: -1) }
                .labelStyle(.iconOnly).tapTarget()
                .help("Previous month")
            Button("Today") {
                viewedMonth = nil
                selectedDay = calendar.currentEpochDay
            }
            .tapTarget()
            Button("Next Month", systemImage: "chevron.forward") { viewedMonth = math.month(month, movedBy: 1) }
                .labelStyle(.iconOnly).tapTarget()
                .help("Next month")
        }
        .fontWeight(.medium)
        .buttonStyle(.plain)
    }
}

private struct MonthGrid: View {
    let month: CalendarComponents
    let calendar: CalendarSystem
    let events: [CalendarEvent]
    let isShort: Bool
    @Binding var selectedDay: Int?

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let math = calendar.math
        let moons = calendar.moons
        let plan = MonthPlan(month: month, math: math)
        let days = plan.weeks.joined().compactMap(\.self)
        let shown = events.filter { event in event.days.map { $0.overlaps(days[0]...days[days.count - 1]) } ?? false }
        let lanes = MonthPlan.lanes(for: shown.compactMap { event in event.days.map { (event.id, $0) } })
        let isTight = textSize.isAccessibilitySize || MonthPlan.columns(of: math) > 8
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(math.weekDays) { day in
                    Text(day.name.prefix(3))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(day.name)
                }
            }
            .padding(.vertical, 4)
            ForEach(Array(plan.weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        if let day {
                            DayCell(day: day, number: math.components(forEpochDay: day).day,
                                    label: math.displayString(forEpochDay: day, epochName: calendar.epochName),
                                    moons: moons.sightings(on: day).filter { $0.phase == .new || $0.phase == .full },
                                    events: shown.filter { $0.happens(on: day) }, lanes: lanes,
                                    isTight: isTight, isShort: isShort, isToday: calendar.currentEpochDay == day, isSelected: selectedDay == day) {
                                selectedDay = day
                            }
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
            }
        }
    }
}

private struct DayCell: View {
    let day: Int
    let number: Int
    let label: String
    /// New and full moons. The other phases would crowd the month.
    let moons: [MoonSighting]
    let events: [CalendarEvent]
    let lanes: [UUID: Int]
    /// No room for the moons beside the number, so they go below it.
    let isTight: Bool
    let isShort: Bool
    let isToday: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: isShort ? 2 : 4) {
                Text("\(number)")
                    .font(.story(.body, weight: isToday ? .semibold : .regular))
                    .foregroundStyle(isToday ? .white : .primary)
                    .frame(minWidth: 28, minHeight: isShort ? 26 : 28)
                    .background { if isToday { RoundedRectangle(cornerRadius: 8).fill(.night) } }
                if isTight { HStack(spacing: 2) { moonMarks }.frame(height: 12) }
                VStack(spacing: isShort ? 1 : 2) {
                    ForEach(0..<3, id: \.self) { lane in
                        EventBar(event: events.first { lanes[$0.id] == lane }, day: day)
                    }
                }
            }
            .padding(.top, isShort ? 0 : 4)
            .frame(maxWidth: .infinity, minHeight: isShort ? 44 : 56, alignment: .top)
            .overlay(alignment: .topTrailing) {
                if !isTight { VStack(spacing: 2) { moonMarks }.padding(4) }
            }
            .background { if isSelected { RoundedRectangle(cornerRadius: 8).fill(Color.accent.opacity(0.14)) } }
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accent, lineWidth: isSelected ? 1.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(((isToday ? ["Today"] : []) + moons.map(\.name) + events.map(\.name)).formatted(.list(type: .and)))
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

/// One day of an event. It runs to the edge of the cell wherever the event goes
/// on, so that several days make one line.
private struct EventBar: View {
    let event: CalendarEvent?
    let day: Int

    var body: some View {
        let starts = event?.days?.lowerBound == day
        let ends = event?.days?.upperBound == day
        let tag = event?.tags?.min { $0.name < $1.name }
        UnevenRoundedRectangle(topLeadingRadius: starts ? 2 : 0, bottomLeadingRadius: starts ? 2 : 0,
                               bottomTrailingRadius: ends ? 2 : 0, topTrailingRadius: ends ? 2 : 0)
            .fill(event == nil ? .clear : tag?.color.color ?? .secondary)
            .frame(height: 4)
            .padding(.leading, starts ? 8 : 0)
            .padding(.trailing, ends ? 8 : 0)
    }
}
