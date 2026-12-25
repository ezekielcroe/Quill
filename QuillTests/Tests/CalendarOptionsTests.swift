import Foundation
import Testing
@testable import Quill

@MainActor
@Suite("Leap years, moons and new calendars")
struct CalendarOptionsTests {
    private func day(_ year: Int, _ month: Int, _ day: Int, in calendar: CalendarSystem) -> Int {
        calendar.math.epochDay(for: CalendarComponents(year: year, monthIndex: month - 1, day: day))
    }

    // MARK: Leap years

    /// Every eleventh day of three centuries, against the system's calendar.
    @Test func januaryToDecemberMatchesActualDates() throws {
        let math = CalendarPlan.earth(1890).math
        var system = Calendar(identifier: .gregorian)
        system.timeZone = .gmt
        let start = try #require(system.date(from: DateComponents(year: 1890, month: 1, day: 1)))
        for epochDay in stride(from: -33_000, through: 77_000, by: 11) {
            let date = try #require(system.date(byAdding: .day, value: epochDay, to: start))
            let expected = system.dateComponents([.year, .month, .day, .weekday], from: date)
            let parts = math.components(forEpochDay: epochDay)
            #expect(parts.year == expected.year && parts.monthIndex + 1 == expected.month && parts.day == expected.day)
            // The system numbers its weekdays from Sunday, as 1.
            #expect(math.weekdayIndex(forEpochDay: epochDay) == (expected.weekday! + 5) % 7)
            #expect(math.epochDay(for: parts) == epochDay)
        }
    }

    @Test func centuriesHaveALeapDayOnlyEveryFourHundredYears() {
        let math = CalendarPlan.earth(1890).math
        #expect(math.dayCount(ofMonth: 1, year: 1900) == 28)
        #expect(math.dayCount(ofMonth: 1, year: 2000) == 29)
        #expect(math.dayCount(ofMonth: 0, year: 2000) == 31)
        #expect(math.nextLeapYear(from: 1897) == 1904)
        #expect(math.nextLeapYear(from: 1904) == 1904)
    }

    @Test func aLeapDayBecomesTheLastDayWhenTheYearHasNone() {
        let math = CalendarPlan.earth(2026).math
        let leapDay = CalendarComponents(year: 2028, monthIndex: 1, day: 29)
        #expect(math.components(forEpochDay: math.epochDay(for: leapDay)) == leapDay)
        var next = leapDay
        next.year = 2029
        #expect(math.components(forEpochDay: math.epochDay(for: next)) == CalendarComponents(year: 2029, monthIndex: 1, day: 28))
    }

    /// One of the GM's own, with years before the first one and far from it.
    @Test(arguments: [false, true]) func everyDateInAnOwnCalendarComesBack(skipsCenturies: Bool) {
        let months = [CalendarMonth(name: "Frost", dayCount: 9, sortOrder: 0), CalendarMonth(name: "Thaw", dayCount: 4, sortOrder: 1)]
        let math = CalendarMath(months: months, weekDays: [], startingYear: 7,
                                leapYears: LeapYears(every: 3, monthID: months[0].id, skipsCenturies: skipsCenturies))
        var last = math.components(forEpochDay: -9_001)
        for epochDay in -9_000...9_000 {
            let parts = math.components(forEpochDay: epochDay)
            #expect(math.epochDay(for: parts) == epochDay)
            #expect((parts.year, parts.monthIndex, parts.day) > (last.year, last.monthIndex, last.day))
            last = parts
        }
        for year in [-99_999, 99_999] {
            let parts = CalendarComponents(year: year, monthIndex: 1, day: 4)
            #expect(math.components(forEpochDay: math.epochDay(for: parts)) == parts)
        }
    }

    @Test func removingTheMonthWithTheLeapDayMovesIt() {
        let calendar = CalendarPlan(months: .even).makeCalendar()
        calendar.leapYears = calendar.usualLeapYears
        #expect(calendar.leapYears?.monthID == calendar.months.last?.id)
        calendar.removeMonth(calendar.months[11])
        #expect(calendar.leapYears?.monthID == calendar.months.last?.id)
        #expect(calendar.math.dayCount(ofMonth: 10, year: 4) == 31)
        while let month = calendar.months.last { calendar.removeMonth(month) }
        #expect(calendar.leapYears == nil)
    }

    @Test func movingAMonthTakesItsLeapDayAndKeepsTheYearsInPlace() throws {
        let calendar = CalendarPlan.earth(2028)
        calendar.leapYears = calendar.usualLeapYears
        let february = calendar.months[1], newYear = day(2029, 1, 1, in: calendar)
        calendar.moveMonth(february, to: 11)
        #expect(calendar.months.map(\.name).suffix(2) == ["December", "February"])
        #expect(calendar.math.months.map(\.id) == calendar.months.map(\.id))
        #expect(calendar.math.dayCount(ofMonth: 11, year: 2028) == 29)
        #expect(calendar.displayString(forEpochDay: 31) == "Day 1 of March, Year 2028 AD")
        #expect(day(2029, 1, 1, in: calendar) == newYear)

        calendar.moveMonth(february, to: 1)
        #expect(calendar.months == CalendarPlan.earth(2028).months.enumerated().map { index, month in
            CalendarMonth(id: calendar.months[index].id, name: month.name, dayCount: month.dayCount, sortOrder: index)
        })
        calendar.moveMonth(february, to: 12)
        #expect(calendar.months[1] == february)
    }

    /// Rows are 50 points apart, and the last has not been on screen.
    @Test func aDraggedMonthGoesBetweenTheRowsAroundIt() {
        let rows = (0..<5).map { _ in UUID() }
        let middles = Dictionary(uniqueKeysWithValues: rows.dropLast().enumerated().map { ($1, CGFloat($0) * 50 + 25) })
        func place(of row: Int, at height: CGFloat) -> Int? {
            MonthRows.drop(of: rows[row], at: height, in: rows, middles: middles)?.place
        }
        #expect(place(of: 1, at: -80) == 0)
        #expect(place(of: 1, at: 30) == nil)
        #expect(place(of: 1, at: 120) == nil)
        #expect(place(of: 1, at: 130) == 2)
        #expect(place(of: 1, at: 900) == 3)
        #expect(place(of: 4, at: 60) == 1)
        #expect(MonthRows.drop(of: rows[1], at: 130, in: rows, middles: middles)?.lineOffset == 25)
        #expect(MonthRows.drop(of: rows[2], at: 60, in: rows, middles: middles)?.lineOffset == -25)
        #expect(MonthRows.drop(of: UUID(), at: 60, in: rows, middles: middles) == nil)
    }

    @Test func changingTheFirstYearKeepsWeekdaysAndTheMoonOnTheirDates() {
        let calendar = CalendarPlan.earth(2026, hasMoon: true)
        calendar.setStartingYear(1929)
        // The day of the Wall Street crash.
        #expect(calendar.math.weekdayName(forEpochDay: day(1929, 10, 29, in: calendar)) == "Tuesday")
        let direct = CalendarPlan.earth(1929, hasMoon: true)
        #expect(abs(calendar.moons[0].newMoon - direct.moons[0].newMoon) < 0.001)
    }

    // MARK: Moons

    /// Eclipses of the sun happen at new moon, and those of the moon at full
    /// moon. The time of day and the average cycle can put it a day out.
    @Test(arguments: [(1919, 5, 29, Moon.Phase.new), (1925, 1, 24, .new), (1999, 8, 11, .new), (2017, 8, 21, .new),
                      (1912, 4, 1, .full), (2000, 1, 21, .full), (2018, 7, 27, .full)])
    func theMoonMatchesKnownEclipses(year: Int, month: Int, dayOfMonth: Int, phase: Moon.Phase) {
        let calendar = CalendarPlan.earth(1890, hasMoon: true)
        let eclipse = day(year, month, dayOfMonth, in: calendar)
        #expect((eclipse - 1...eclipse + 1).contains { calendar.moons[0].phase(on: $0) == phase })
    }

    @Test(arguments: [8, 28, 29.530589, 328]) func phasesComeInOrder(cycle: Double) {
        let moon = Moon(name: "Moon", cycle: cycle, newMoon: 0.5)
        var days: [Moon.Phase: Int] = [:]
        var last = moon.phase(on: -400)
        for day in -399...2_000 {
            let phase = moon.phase(on: day)
            #expect(phase == last || phase.rawValue == (last.rawValue + 1) % 8)
            if phase == last { #expect(phase.rawValue % 2 == 1, "A \(phase.name) lasts one day") }
            last = phase
            days[phase, default: 0] += 1
        }
        #expect(days.count == 8)
    }

    @Test func choosingAPhaseSetsItForThatDay() {
        for cycle in [8, 9.5, 28, 1000] {
            for phase in Moon.Phase.allCases {
                for day in [-70, 0, 12_345] {
                    var moon = Moon(name: "Moon", cycle: cycle, newMoon: 3)
                    moon.set(phase, on: day)
                    #expect(moon.phase(on: day) == phase)
                    moon.setCycle(cycle + 11, keeping: day)
                    #expect(moon.phase(on: day) == phase)
                }
            }
        }
    }

    @Test func aCycleStaysWithinItsLimits() {
        var moon = Moon(name: "Moon", cycle: 28, newMoon: 0)
        moon.setCycle(0, keeping: 0)
        #expect(moon.cycle == 8)
        moon.setCycle(.infinity, keeping: 0)
        #expect(moon.cycle == 1000)
    }

    @Test func addingAMoonLaterMatchesOneFromTheStart() {
        let later = CalendarPlan.earth(1925), start = CalendarPlan.earth(1925, hasMoon: true)
        #expect(abs(later.usualMoon.newMoon - start.moons[0].newMoon) < 0.001)

        let own = CalendarPlan(months: .even).makeCalendar()
        own.currentEpochDay = 40
        own.moons.append(own.usualMoon)
        #expect(own.moons[0].phase(on: 40) == .new)
        #expect(own.usualMoon.name == "Moon 2")
    }

    /// One moon needs no name. With several, each has to say which it is.
    @Test func severalMoonsAreNamed() {
        let moon = Moon(name: "Moon", cycle: 28, newMoon: 0.5), red = Moon(name: "Red", cycle: 14, newMoon: 0.5)
        #expect([moon].sightings(on: 0).map(\.name) == ["New moon"])
        #expect([moon, red].sightings(on: 7).map(\.name) == ["Moon: First quarter", "Red: Full moon"])
        #expect([Moon]().sightings(on: 0).isEmpty)
    }

    // MARK: New calendars

    @Test func anOwnCalendarIsReadyToUse() {
        var plan = CalendarPlan(months: .even)
        #expect(!plan.hasLeapYears && plan.firstYear == 1)
        (plan.monthCount, plan.daysPerMonth, plan.daysPerWeek) = (13, 28, 10)
        plan.hasLeapYears = true
        plan.leapYearEvery = 5
        plan.hasMoon = true
        let calendar = plan.makeCalendar()
        #expect(calendar.math.isValid && calendar.math.daysPerYear == 364)
        #expect(calendar.math.dayCount(ofMonth: 12, year: 5) == 29)
        #expect(calendar.weekDays.map(\.name).prefix(3) == ["1st day", "2nd day", "3rd day"])
        #expect(calendar.moons[0].phase(on: 0) == .new && calendar.moons[0].phase(on: 14) == .full)
    }

    @Test func leavingOutLeapYearsKeepsEveryYearTheSame() {
        var plan = CalendarPlan()
        plan.firstYear = 2027
        plan.hasLeapYears = false
        let calendar = plan.makeCalendar()
        #expect(calendar.math.dayCount(ofMonth: 1, year: 2028) == 28)
        #expect(calendar.math.weekdayName(forEpochDay: 0) == "Friday")
    }
}
