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

    var monthsData: Data?
    var weekDaysData: Data?
    var cyclesData: Data?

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

    var cycles: [CalendarCycle] {
        get { (cyclesData.flatMap { try? JSONDecoder().decode([CalendarCycle].self, from: $0) }) ?? [] }
        set { cyclesData = try? JSONEncoder().encode(newValue) }
    }

    /// The conversion engine for this structure. Cheap to construct.
    var math: CalendarMath {
        CalendarMath(months: months, weekDays: weekDays, startingYear: startingYear)
    }

    func displayString(forEpochDay day: Int) -> String {
        math.displayString(forEpochDay: day, epochName: epochName)
    }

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

    // MARK: Presets

    /// January to December, always 365 days. The first day is a Monday, so
    /// weekdays don't match those of the same year on Earth.
    static func gregorian(startingYear: Int = 2026) -> CalendarSystem {
        let cal = CalendarSystem(epochName: "AD", startingYear: startingYear)
        let monthDefs: [(String, Int)] = [
            ("January", 31), ("February", 28), ("March", 31), ("April", 30),
            ("May", 31), ("June", 30), ("July", 31), ("August", 31),
            ("September", 30), ("October", 31), ("November", 30), ("December", 31),
        ]
        cal.months = monthDefs.enumerated().map { CalendarMonth(name: $1.0, dayCount: $1.1, sortOrder: $0) }
        cal.weekDays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
            .enumerated().map { WeekDay(name: $1, sortOrder: $0) }
        return cal
    }
}
