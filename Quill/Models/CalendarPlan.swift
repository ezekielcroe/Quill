import Foundation

/// What the GM chooses about a calendar when a campaign is made. Settings can
/// change all of it later.
struct CalendarPlan: Equatable {
    enum Months: String, Decodable {
        /// January to December.
        case earth
        /// A number of months of the same length, for the GM to name.
        case even
    }

    private(set) var months: Months
    var firstYear: Int
    var monthCount = 12
    var daysPerMonth = 30
    var daysPerWeek = 7
    var hasLeapYears: Bool
    /// Only for the GM's own months. January to December has its own rule.
    var leapYearEvery = 4
    var hasMoon = false
    /// Only for the GM's own months.
    var moonCycle = 28

    init(months: Months = .earth) {
        self.months = months
        hasLeapYears = months == .earth
        firstYear = months == .earth ? Calendar(identifier: .gregorian).component(.year, from: .now) : 1
    }

    func makeCalendar() -> CalendarSystem {
        months == .earth ? earthCalendar() : evenCalendar()
    }

    private func evenCalendar() -> CalendarSystem {
        let calendar = CalendarSystem(startingYear: firstYear)
        let months = (0..<monthCount).map { CalendarMonth(name: "Month \($0 + 1)", dayCount: daysPerMonth, sortOrder: $0) }
        calendar.months = months
        calendar.weekDays = (0..<daysPerWeek).map { WeekDay(name: daysPerWeek == 7 ? WeekDay.usualNames[$0] : WeekDay.numbered($0), sortOrder: $0) }
        if hasLeapYears, let last = months.last { calendar.leapYears = LeapYears(every: leapYearEvery, monthID: last.id) }
        if hasMoon { calendar.moons = [Moon(name: "Moon", cycle: Double(moonCycle), newMoon: 0.5)] }
        return calendar
    }

    static let earthMonths: [(name: String, dayCount: Int)] = [
        ("January", 31), ("February", 28), ("March", 31), ("April", 30), ("May", 31), ("June", 30),
        ("July", 31), ("August", 31), ("September", 30), ("October", 31), ("November", 30), ("December", 31),
    ]

    /// Weekdays and the moon match actual dates. Weekdays drift if the GM
    /// leaves out leap years.
    private func earthCalendar() -> CalendarSystem {
        // Built around 1 January 2000, a Saturday.
        let calendar = CalendarSystem(epochName: "AD", startingYear: 2000)
        calendar.months = Self.earthMonths.enumerated().map { CalendarMonth(name: $1.name, dayCount: $1.dayCount, sortOrder: $0) }
        calendar.weekDays = WeekDay.usualNames.enumerated().map { WeekDay(name: $1, sortOrder: $0) }
        calendar.firstWeekday = 5
        calendar.leapYears = calendar.usualLeapYears
        if hasMoon { calendar.moons = [.earth] }
        calendar.setStartingYear(firstYear)
        if !hasLeapYears { calendar.leapYears = nil }
        return calendar
    }
}

extension WeekDay {
    static let usualNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// "1st day" for 0. The month shows three letters, so the number is first.
    static func numbered(_ index: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return "\(formatter.string(from: NSNumber(value: index + 1)) ?? "\(index + 1)") day"
    }
}

extension CalendarPlan: Decodable {
    private enum Key: CodingKey { case months, firstYear, hasMoon }

    /// From a starter set, which only says what is different.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        self.init(months: try values.decode(Months.self, forKey: .months))
        firstYear = try values.decodeIfPresent(Int.self, forKey: .firstYear) ?? firstYear
        hasMoon = try values.decodeIfPresent(Bool.self, forKey: .hasMoon) ?? false
    }
}
