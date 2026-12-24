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

struct CalendarCycle: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var period: Int
    var phases: [String]
}

/// Human-readable coordinates derived from an epoch day. Never stored —
/// events and the current date persist absolute epoch days, so editing the
/// calendar structure re-derives display without corrupting stored dates.
struct CalendarComponents: Hashable, Sendable {
    var year: Int
    var monthIndex: Int   // 0-based, in sortOrder
    var day: Int          // 1-based
}

// MARK: - Calendar Math

/// Pure conversion engine between absolute epoch days and calendar
/// components. Epoch day 0 = day 1 of month 0 of `startingYear`.
/// All arithmetic uses floored division/modulo so days before the epoch
/// (negative epoch days) resolve correctly — this replaces the old
/// `dayOffset` whose sign-preserving `%` misaligned the weekday grid.
struct CalendarMath: Sendable {
    let months: [CalendarMonth]     // pre-sorted by sortOrder
    let weekDays: [WeekDay]         // pre-sorted by sortOrder
    let startingYear: Int

    init(months: [CalendarMonth], weekDays: [WeekDay], startingYear: Int) {
        self.months = months.sorted { $0.sortOrder < $1.sortOrder }
        self.weekDays = weekDays.sorted { $0.sortOrder < $1.sortOrder }
        self.startingYear = startingYear
    }

    var daysPerYear: Int { max(months.reduce(0) { $0 + $1.dayCount }, 1) }
    var weekLength: Int { weekDays.count }
    var isValid: Bool { !months.isEmpty && months.allSatisfy { $0.dayCount > 0 } }

    // MARK: Floored arithmetic

    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        return (a % b != 0 && (a < 0) != (b < 0)) ? q - 1 : q
    }

    private static func positiveMod(_ a: Int, _ b: Int) -> Int {
        ((a % b) + b) % b
    }

    // MARK: Conversions

    func components(forEpochDay epochDay: Int) -> CalendarComponents {
        guard isValid else { return CalendarComponents(year: startingYear, monthIndex: 0, day: 1) }
        let yearOffset = Self.floorDiv(epochDay, daysPerYear)
        var dayOfYear = epochDay - yearOffset * daysPerYear  // 0 ..< daysPerYear
        var monthIndex = 0
        for (i, month) in months.enumerated() {
            if dayOfYear < month.dayCount { monthIndex = i; break }
            dayOfYear -= month.dayCount
            monthIndex = i
        }
        return CalendarComponents(year: startingYear + yearOffset, monthIndex: monthIndex, day: dayOfYear + 1)
    }

    func epochDay(for components: CalendarComponents) -> Int {
        guard isValid else { return 0 }
        let clampedMonth = min(max(components.monthIndex, 0), months.count - 1)
        var days = (components.year - startingYear) * daysPerYear
        for i in 0..<clampedMonth { days += months[i].dayCount }
        days += min(max(components.day, 1), months[clampedMonth].dayCount) - 1
        return days
    }

    /// 0-based weekday index for an epoch day. Correct for negative days.
    func weekdayIndex(forEpochDay epochDay: Int) -> Int? {
        guard weekLength > 0 else { return nil }
        return Self.positiveMod(epochDay, weekLength)
    }

    func weekdayName(forEpochDay epochDay: Int) -> String? {
        guard let index = weekdayIndex(forEpochDay: epochDay) else { return nil }
        return weekDays[index].name
    }

    /// Phase of a cycle (lunar, seasonal) on a given day, if the cycle has phases.
    func phase(of cycle: CalendarCycle, forEpochDay epochDay: Int) -> String? {
        guard cycle.period > 0, !cycle.phases.isEmpty else { return nil }
        let positionInCycle = Self.positiveMod(epochDay, cycle.period)
        let phaseLength = max(cycle.period / cycle.phases.count, 1)
        let phaseIndex = min(positionInCycle / phaseLength, cycle.phases.count - 1)
        return cycle.phases[phaseIndex]
    }

    // MARK: Display

    func displayString(forEpochDay epochDay: Int, epochName: String) -> String {
        let c = components(forEpochDay: epochDay)
        let monthName = months.indices.contains(c.monthIndex) ? months[c.monthIndex].name : "Month \(c.monthIndex + 1)"
        let suffix = epochName.isEmpty ? "" : " \(epochName)"
        return "Day \(c.day) of \(monthName), Year \(c.year)\(suffix)"
    }
}
