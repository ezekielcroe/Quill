import Foundation

/// A moon, which goes through the same phases again and again.
nonisolated struct Moon: Codable, Identifiable, Hashable, Sendable {
    /// In order. The even ones fall on a single day and the odd ones fill the
    /// days between.
    enum Phase: Int, CaseIterable, Identifiable, Sendable {
        case new, waxingCrescent, firstQuarter, waxingGibbous, full, waningGibbous, lastQuarter, waningCrescent
        var id: Self { self }

        var name: String {
            switch self {
            case .new: "New moon"
            case .waxingCrescent: "Waxing crescent"
            case .firstQuarter: "First quarter"
            case .waxingGibbous: "Waxing gibbous"
            case .full: "Full moon"
            case .waningGibbous: "Waning gibbous"
            case .lastQuarter: "Last quarter"
            case .waningCrescent: "Waning crescent"
            }
        }

        var systemImage: String {
            switch self {
            case .new: "moonphase.new.moon"
            case .waxingCrescent: "moonphase.waxing.crescent"
            case .firstQuarter: "moonphase.first.quarter"
            case .waxingGibbous: "moonphase.waxing.gibbous"
            case .full: "moonphase.full.moon"
            case .waningGibbous: "moonphase.waning.gibbous"
            case .lastQuarter: "moonphase.last.quarter"
            case .waningCrescent: "moonphase.waning.crescent"
            }
        }
    }

    /// A shorter cycle has no room for all eight phases.
    static let cycleLimits = 8.0...1000.0

    var id: UUID = UUID()
    var name: String
    /// Days from one new moon to the next.
    var cycle: Double
    /// When one of its new moons is, as an epoch day and a part of that day.
    var newMoon: Double

    /// Counting from 1 January 2000. The new moon of that month was on the
    /// 6th, at 18:14 in London.
    static var earth: Moon { Moon(name: "Moon", cycle: 29.530_589, newMoon: 5.76) }

    func phase(on day: Int) -> Phase {
        let start = (Double(day) - newMoon) / cycle * 4
        let quarter = start.rounded(.up)
        let isOnThisDay = quarter < start + 4 / cycle
        let index = (isOnThisDay ? quarter : start.rounded(.down)).truncatingRemainder(dividingBy: 4)
        return Phase(rawValue: (Int(index) + 4) % 4 * 2 + (isOnThisDay ? 0 : 1)) ?? .new
    }

    /// How far through its cycle the moon is at noon, from 0 for new, through
    /// 0.5 for full, to just under 1.
    func age(on day: Int) -> Double {
        let turns = (Double(day) + 0.5 - newMoon) / cycle
        return turns - turns.rounded(.down)
    }

    /// Lines the cycle up so that a day has a phase.
    mutating func set(_ phase: Phase, on day: Int) {
        newMoon = Double(day) + 0.5 - cycle * Double(phase.rawValue) / 8
    }

    /// Changes the cycle without moving the moon on a day.
    mutating func setCycle(_ days: Double, keeping day: Int) {
        let days = min(max(days, Self.cycleLimits.lowerBound), Self.cycleLimits.upperBound)
        let noon = Double(day) + 0.5
        newMoon = noon - (noon - newMoon) / cycle * days
        cycle = days
    }
}

/// What a moon looks like on one day.
nonisolated struct MoonSighting: Identifiable {
    let moon: Moon
    let phase: Moon.Phase
    /// The phase, and which moon it is if there are several.
    let name: String

    var id: UUID { moon.id }
}

nonisolated extension [Moon] {
    func sightings(on day: Int) -> [MoonSighting] {
        map { moon in
            let phase = moon.phase(on: day)
            return MoonSighting(moon: moon, phase: phase, name: self.count == 1 ? phase.name : "\(moon.name): \(phase.name)")
        }
    }
}
