import Testing
import Foundation
@testable import Quill

// MARK: - CalendarMath

@Suite("CalendarMath")
struct CalendarMathTests {

    private var gregorian: CalendarMath {
        let months: [(String, Int)] = [
            ("January", 31), ("February", 28), ("March", 31), ("April", 30),
            ("May", 31), ("June", 30), ("July", 31), ("August", 31),
            ("September", 30), ("October", 31), ("November", 30), ("December", 31),
        ]
        return CalendarMath(
            months: months.enumerated().map { CalendarMonth(name: $1.0, dayCount: $1.1, sortOrder: $0) },
            weekDays: (0..<7).map { WeekDay(name: "Day\($0)", sortOrder: $0) },
            startingYear: 2026
        )
    }

    @Test func epochDayZeroIsFirstDay() {
        let c = gregorian.components(forEpochDay: 0)
        #expect(c.year == 2026)
        #expect(c.monthIndex == 0)
        #expect(c.day == 1)
    }

    @Test func lastDayOfYear() {
        let c = gregorian.components(forEpochDay: 364)
        #expect(c.year == 2026)
        #expect(c.monthIndex == 11)
        #expect(c.day == 31)
    }

    @Test func firstDayOfNextYear() {
        let c = gregorian.components(forEpochDay: 365)
        #expect(c.year == 2027)
        #expect(c.monthIndex == 0)
        #expect(c.day == 1)
    }

    @Test func dayBeforeEpochIsPreviousYearEnd() {
        let c = gregorian.components(forEpochDay: -1)
        #expect(c.year == 2025)
        #expect(c.monthIndex == 11)
        #expect(c.day == 31)
    }

    @Test func deepNegativeYear() {
        let c = gregorian.components(forEpochDay: -365)
        #expect(c.year == 2025)
        #expect(c.monthIndex == 0)
        #expect(c.day == 1)
    }

    @Test func monthBoundary() {
        // Day 31 is Feb 1 (0-indexed epoch day 31).
        let c = gregorian.components(forEpochDay: 31)
        #expect(c.monthIndex == 1)
        #expect(c.day == 1)
    }

    @Test func roundTripSweep() {
        let math = gregorian
        for epochDay in stride(from: -800, through: 800, by: 13) {
            let c = math.components(forEpochDay: epochDay)
            #expect(math.epochDay(for: c) == epochDay, "round trip failed at \(epochDay)")
        }
    }

    @Test func weekdayIsPositiveForNegativeDays() {
        let math = gregorian
        #expect(math.weekdayIndex(forEpochDay: 0) == 0)
        #expect(math.weekdayIndex(forEpochDay: -1) == 6)
        #expect(math.weekdayIndex(forEpochDay: -7) == 0)
        #expect(math.weekdayIndex(forEpochDay: -8) == 6)
    }

    @Test func weekdayAdvancesAcrossYearBoundary() {
        let math = gregorian
        let before = math.weekdayIndex(forEpochDay: 364)!
        let after = math.weekdayIndex(forEpochDay: 365)!
        #expect(after == (before + 1) % 7)
    }

    @Test func cyclePhases() {
        let math = gregorian
        let moon = CalendarCycle(name: "Moon", period: 8, phases: ["New", "Waxing", "Full", "Waning"])
        #expect(math.phase(of: moon, forEpochDay: 0) == "New")
        #expect(math.phase(of: moon, forEpochDay: 2) == "Waxing")
        #expect(math.phase(of: moon, forEpochDay: 7) == "Waning")
        #expect(math.phase(of: moon, forEpochDay: 8) == "New")
        #expect(math.phase(of: moon, forEpochDay: -1) == "Waning")
    }

    @Test func emptyStructureIsSafe() {
        let math = CalendarMath(months: [], weekDays: [], startingYear: 1)
        #expect(!math.isValid)
        #expect(math.weekdayIndex(forEpochDay: 5) == nil)
        let c = math.components(forEpochDay: 100)
        #expect(c.year == 1 && c.monthIndex == 0 && c.day == 1)
    }

    @Test func unevenMonthCalendar() {
        let math = CalendarMath(
            months: [
                CalendarMonth(name: "Frost", dayCount: 40, sortOrder: 0),
                CalendarMonth(name: "Thaw", dayCount: 25, sortOrder: 1),
                CalendarMonth(name: "Harvest", dayCount: 33, sortOrder: 2),
            ],
            weekDays: (0..<5).map { WeekDay(name: "D\($0)", sortOrder: $0) },
            startingYear: 1
        )
        #expect(math.daysPerYear == 98)
        let c = math.components(forEpochDay: 40)
        #expect(c.monthIndex == 1 && c.day == 1)
        for epochDay in stride(from: -200, through: 200, by: 7) {
            let comp = math.components(forEpochDay: epochDay)
            #expect(math.epochDay(for: comp) == epochDay)
        }
    }
}
