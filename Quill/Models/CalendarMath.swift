import Foundation

// MARK: - Calendar Structure Value Types

struct CalendarMonth: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var dayCount: Int
    var sortOrder: Int
}

struct WeekDay: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var sortOrder: Int
}

/// One more day in one of the months, every few years.
nonisolated struct LeapYears: Codable, Hashable, Sendable {
    /// Leap years are those that divide evenly by this.
    var every: Int = 4
    var monthID: UUID
    /// Leaves out years that end in 00, unless they divide by 400. 1900 had
    /// no leap day, and 2000 did.
    var skipsCenturies = false

    static let limits = 2...100

    func includes(_ year: Int) -> Bool {
        year % every == 0 && (!skipsCenturies || year % 100 != 0 || year % 400 == 0)
    }
}

/// The year, month and day of an epoch day. Never stored: events and the
/// current date keep epoch days, so editing the calendar can't damage them.
struct CalendarComponents: Hashable, Sendable {
    var year: Int
    var monthIndex: Int   // 0-based, in sortOrder
    var day: Int          // 1-based
}

// MARK: - Calendar Math

/// Turns epoch days into dates and back. Epoch day 0 is the first day of
/// `startingYear`. Division always rounds down, so that days before then,
/// which are negative, land on the right date and weekday.
struct CalendarMath: Sendable {
    let months: [CalendarMonth]     // pre-sorted by sortOrder
    let weekDays: [WeekDay]         // pre-sorted by sortOrder
    let startingYear: Int
    /// The weekday that `startingYear` begins on, counted from the first.
    let firstWeekday: Int
    private let leapYears: LeapYears?

    init(months: [CalendarMonth], weekDays: [WeekDay], startingYear: Int, firstWeekday: Int = 0, leapYears: LeapYears? = nil) {
        self.months = months.sorted { $0.sortOrder < $1.sortOrder }
        self.weekDays = weekDays.sorted { $0.sortOrder < $1.sortOrder }
        self.startingYear = startingYear
        self.firstWeekday = firstWeekday
        // The extra day goes if its month does.
        self.leapYears = leapYears.flatMap { rule in rule.every > 0 && months.contains { $0.id == rule.monthID } ? rule : nil }
    }

    /// Without a leap day.
    var daysPerYear: Int { max(months.reduce(0) { $0 + $1.dayCount }, 1) }
    var weekLength: Int { weekDays.count }
    var isValid: Bool { !months.isEmpty && months.allSatisfy { $0.dayCount > 0 } }

    /// Keeps a slip of the finger from overflowing the conversion to days.
    static let yearLimits = -99_999...99_999

    // MARK: Floored arithmetic

    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    private static func positiveMod(_ a: Int, _ b: Int) -> Int {
        ((a % b) + b) % b
    }

    // MARK: Leap years

    /// How long a month is in a given year.
    func dayCount(ofMonth index: Int, year: Int) -> Int {
        guard let leapYears, months[index].id == leapYears.monthID, leapYears.includes(year) else { return months[index].dayCount }
        return months[index].dayCount + 1
    }

    /// The first leap year from a year on.
    func nextLeapYear(from year: Int) -> Int? {
        guard let leapYears else { return nil }
        // Skipped centuries can leave up to 400 multiples in between.
        return (year...(year + leapYears.every * 400)).first(where: leapYears.includes)
    }

    /// Leap days in all the years before one, up to a constant that cancels
    /// out when two of these are compared.
    private func leapDays(before year: Int) -> Int {
        guard let leapYears else { return 0 }
        func multiples(of number: Int) -> Int { Self.floorDiv(year - 1, number) }
        func shared(with other: Int) -> Int {
            var (a, b) = (leapYears.every, other)
            while b != 0 { (a, b) = (b, a % b) }
            return leapYears.every / a * other
        }
        guard leapYears.skipsCenturies else { return multiples(of: leapYears.every) }
        return multiples(of: leapYears.every) - multiples(of: shared(with: 100)) + multiples(of: shared(with: 400))
    }

    private func firstDay(of year: Int) -> Int {
        (year - startingYear) * daysPerYear + leapDays(before: year) - leapDays(before: startingYear)
    }

    /// Starts from a guess that ignores leap days. Each step then moves by no
    /// more years than the days left over must hold, so it never goes too far.
    private func year(ofEpochDay epochDay: Int) -> Int {
        var year = startingYear + Self.floorDiv(epochDay, daysPerYear)
        while true {
            let first = firstDay(of: year)
            if epochDay < first {
                year -= max((first - epochDay) / (daysPerYear + 1), 1)
            } else if epochDay >= firstDay(of: year + 1) {
                year += max((epochDay - first) / (daysPerYear + 1), 1)
            } else {
                return year
            }
        }
    }

    // MARK: Conversions

    func components(forEpochDay epochDay: Int) -> CalendarComponents {
        guard isValid else { return CalendarComponents(year: startingYear, monthIndex: 0, day: 1) }
        let year = year(ofEpochDay: epochDay)
        var day = epochDay - firstDay(of: year)
        var monthIndex = 0
        while monthIndex < months.count - 1, day >= dayCount(ofMonth: monthIndex, year: year) {
            day -= dayCount(ofMonth: monthIndex, year: year)
            monthIndex += 1
        }
        return CalendarComponents(year: year, monthIndex: monthIndex, day: day + 1)
    }

    func epochDay(for components: CalendarComponents) -> Int {
        guard isValid else { return 0 }
        let clampedMonth = min(max(components.monthIndex, 0), months.count - 1)
        var days = firstDay(of: components.year)
        for i in 0..<clampedMonth { days += dayCount(ofMonth: i, year: components.year) }
        days += min(max(components.day, 1), dayCount(ofMonth: clampedMonth, year: components.year)) - 1
        return days
    }

    /// The first of a month some months before or after another. A month that
    /// has been removed from the calendar since gives the last one there is.
    func month(_ month: CalendarComponents, movedBy change: Int = 0) -> CalendarComponents {
        guard isValid else { return CalendarComponents(year: month.year, monthIndex: 0, day: 1) }
        let place = month.year * months.count + min(max(month.monthIndex, 0), months.count - 1) + change
        return CalendarComponents(year: Self.floorDiv(place, months.count), monthIndex: Self.positiveMod(place, months.count), day: 1)
    }

    /// 0-based weekday index for an epoch day. Correct for negative days.
    func weekdayIndex(forEpochDay epochDay: Int) -> Int? {
        guard weekLength > 0 else { return nil }
        return Self.positiveMod(epochDay + firstWeekday, weekLength)
    }

    func weekdayName(forEpochDay epochDay: Int) -> String? {
        guard let index = weekdayIndex(forEpochDay: epochDay) else { return nil }
        return weekDays[index].name
    }

    // MARK: Display

    func displayString(forEpochDay epochDay: Int, epochName: String) -> String {
        let c = components(forEpochDay: epochDay)
        let monthName = months.indices.contains(c.monthIndex) ? months[c.monthIndex].name : "Month \(c.monthIndex + 1)"
        return "Day \(c.day) of \(monthName), \(displayString(forYear: c.year, epochName: epochName))"
    }

    /// "Year 412 AR".
    func displayString(forYear year: Int, epochName: String) -> String {
        epochName.isEmpty ? "Year \(year)" : "Year \(year) \(epochName)"
    }
}
