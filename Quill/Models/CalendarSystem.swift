import Foundation
import SwiftData

/// Defines an arbitrary calendar system for a campaign.
/// Supports custom months, week structures, and periodic cycles.
@Model
final class CalendarSystem {
    var id: UUID = UUID()
    var epochName: String = ""
    var startingYear: Int = 1

    /// Ordered list of months with names and day counts.
    var monthsData: Data?

    /// Ordered list of day names for the week.
    var weekDaysData: Data?

    /// Optional periodic cycles (lunar phases, seasons, etc.).
    var cyclesData: Data?

    /// The current date in the campaign timeline.
    var currentDateData: Data?

    // MARK: - Relationships

    var campaign: Campaign?

    // MARK: - Computed

    var months: [CalendarMonth] {
        get {
            guard let data = monthsData else { return [] }
            return (try? JSONDecoder().decode([CalendarMonth].self, from: data)) ?? []
        }
        set { monthsData = try? JSONEncoder().encode(newValue) }
    }

    var weekDays: [WeekDay] {
        get {
            guard let data = weekDaysData else { return [] }
            return (try? JSONDecoder().decode([WeekDay].self, from: data)) ?? []
        }
        set { weekDaysData = try? JSONEncoder().encode(newValue) }
    }

    var cycles: [CalendarCycle] {
        get {
            guard let data = cyclesData else { return [] }
            return (try? JSONDecoder().decode([CalendarCycle].self, from: data)) ?? []
        }
        set { cyclesData = try? JSONEncoder().encode(newValue) }
    }

    var currentDate: CalendarDate? {
        get { CalendarDate.from(currentDateData) }
        set { currentDateData = newValue?.toData() }
    }

    // MARK: - Helpers

    var totalDaysInYear: Int {
        months.reduce(0) { $0 + $1.dayCount }
    }

    var weekLength: Int {
        weekDays.count
    }

    /// Get the month for a given day-of-year (1-based).
    func month(forDayOfYear day: Int) -> (month: CalendarMonth, dayInMonth: Int)? {
        var remaining = day
        for month in months.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            if remaining <= month.dayCount {
                return (month, remaining)
            }
            remaining -= month.dayCount
        }
        return nil
    }

    /// Get the weekday name for a given absolute day count from epoch.
    func weekDayName(forAbsoluteDay day: Int) -> String? {
        guard !weekDays.isEmpty else { return nil }
        let sorted = weekDays.sorted { $0.sortOrder < $1.sortOrder }
        let index = ((day - 1) % sorted.count + sorted.count) % sorted.count
        return sorted[index].name
    }

    // MARK: - Init

    init(epochName: String = "Year", startingYear: Int = 1) {
        self.id = UUID()
        self.epochName = epochName
        self.startingYear = startingYear
    }

    // MARK: - Presets

    /// Standard Gregorian calendar as a starter kit preset.
    static func gregorian() -> CalendarSystem {
        let cal = CalendarSystem(epochName: "AD", startingYear: 2026)
        cal.months = [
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
        cal.weekDays = [
            WeekDay(name: "Monday", sortOrder: 0),
            WeekDay(name: "Tuesday", sortOrder: 1),
            WeekDay(name: "Wednesday", sortOrder: 2),
            WeekDay(name: "Thursday", sortOrder: 3),
            WeekDay(name: "Friday", sortOrder: 4),
            WeekDay(name: "Saturday", sortOrder: 5),
            WeekDay(name: "Sunday", sortOrder: 6),
        ]
        cal.currentDate = CalendarDate(year: 1, monthIndex: 0, day: 1)
        return cal
    }
}
