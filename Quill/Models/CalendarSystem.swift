import Foundation
import SwiftData

/// Calendar structure for a campaign. Dates elsewhere in the model are
/// absolute epoch days (Int); this model owns the structure that turns
/// them into year/month/day for display.
@Model
final class CalendarSystem {
    var id: UUID = UUID()
    var epochName: String = ""
    var startingYear: Int = 1
    /// The weekday that the first year begins on, counted from the first.
    var firstWeekday: Int = 0

    var monthsData: Data?
    var weekDaysData: Data?
    var leapYearsData: Data?
    var moonsData: Data?

    /// The campaign's current date as an absolute epoch day.
    var currentEpochDay: Int = 0

    /// Whether players can see the current date.
    var isDateShared: Bool = false

    var campaign: Campaign?

    // MARK: Structure accessors

    var months: [CalendarMonth] {
        get { (monthsData.flatMap { try? JSONDecoder().decode([CalendarMonth].self, from: $0) }) ?? [] }
        set { monthsData = try? JSONEncoder().encode(newValue) }
    }

    var weekDays: [WeekDay] {
        get { (weekDaysData.flatMap { try? JSONDecoder().decode([WeekDay].self, from: $0) }) ?? [] }
        set { weekDaysData = try? JSONEncoder().encode(newValue) }
    }

    /// Nil when every year is the same length.
    var leapYears: LeapYears? {
        get { leapYearsData.flatMap { try? JSONDecoder().decode(LeapYears.self, from: $0) } }
        set { leapYearsData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    var moons: [Moon] {
        get { (moonsData.flatMap { try? JSONDecoder().decode([Moon].self, from: $0) }) ?? [] }
        set { moonsData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    // MARK: Changing the structure

    /// Changes which year the campaign's first day is in. Each date keeps its
    /// weekday and its moon.
    func setStartingYear(_ year: Int) {
        let first = math.epochDay(for: CalendarComponents(year: year, monthIndex: 0, day: 1))
        firstWeekday = math.weekdayIndex(forEpochDay: first) ?? firstWeekday
        for index in moons.indices { moons[index].newMoon -= Double(first) }
        startingYear = year
    }

    /// Moves the leap day to the last month left, if its own month goes.
    func removeMonth(_ month: CalendarMonth) {
        months.removeAll { $0.id == month.id }
        guard leapYears?.monthID == month.id else { return }
        if let last = months.last { leapYears?.monthID = last.id } else { leapYears = nil }
    }

    /// Moves a month to another place in the year, counting from 0. The leap
    /// day goes with its month.
    func moveMonth(_ month: CalendarMonth, to place: Int) {
        var order = months
        guard let index = order.firstIndex(where: { $0.id == month.id }), order.indices.contains(place) else { return }
        order.insert(order.remove(at: index), at: place)
        for index in order.indices { order[index].sortOrder = index }
        months = order
    }

    /// Keeps the first year starting on the same weekday, unless it is the
    /// one that goes.
    func removeWeekday(_ day: WeekDay) {
        guard let index = weekDays.firstIndex(where: { $0.id == day.id }) else { return }
        weekDays.remove(at: index)
        if index < firstWeekday { firstWeekday -= 1 }
    }

    /// What leap years are like until the GM changes them.
    var usualLeapYears: LeapYears? {
        if isEarth { return LeapYears(every: 4, monthID: months[1].id, skipsCenturies: true) }
        return months.last.map { LeapYears(monthID: $0.id) }
    }

    /// The Moon as it is on actual dates, or for the GM's own months one that
    /// is new today.
    var usualMoon: Moon {
        var moon = Moon.earth
        if isEarth {
            moon.newMoon += Double(math.epochDay(for: CalendarComponents(year: 2000, monthIndex: 0, day: 1)))
        } else {
            moon.cycle = 28
            moon.set(.new, on: currentEpochDay)
        }
        if !moons.isEmpty { moon.name = "Moon \(moons.count + 1)" }
        return moon
    }

    /// January to December, whatever the GM calls the months.
    private var isEarth: Bool { months.map(\.dayCount) == CalendarPlan.earthMonths.map(\.dayCount) }

    /// The conversion engine for this structure. Cheap to construct.
    var math: CalendarMath {
        CalendarMath(months: months, weekDays: weekDays, startingYear: startingYear, firstWeekday: firstWeekday, leapYears: leapYears)
    }

    func displayString(forEpochDay day: Int) -> String {
        math.displayString(forEpochDay: day, epochName: epochName)
    }

    func displayString(forYear year: Int) -> String { math.displayString(forYear: year, epochName: epochName) }

    /// "Day 3 of Harvest, Year 412", or a range. Nil without a date.
    func displayString(for event: CalendarEvent) -> String? {
        guard let start = event.startEpochDay else { return nil }
        let first = displayString(forEpochDay: start)
        guard let end = event.endEpochDay, end > start else { return first }
        return "\(first) to \(displayString(forEpochDay: end))"
    }

    init(epochName: String = "", startingYear: Int = 1) {
        self.id = UUID()
        self.epochName = epochName
        self.startingYear = startingYear
    }
}
