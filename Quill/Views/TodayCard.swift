import SwiftData
import SwiftUI

/// Today under the night sky, with the days around it to move to, and what
/// falls on it.
struct TodayCard: View {
    @Bindable var calendar: CalendarSystem
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let today = calendar.currentEpochDay
        NightCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    DateTitle(day: today, calendar: calendar)
                    Spacer(minLength: 0)
                    Sky(moons: calendar.moons, day: today)
                }
                DayRibbon(calendar: calendar, campaign: campaign, onMove: move)
            }
            .padding(16)
        } content: {
            ForEach(campaign.events(on: today)) { event in
                HStack(spacing: 12) {
                    RowLink(to: .event(event.id)) { Text(event.name).font(.story(.body, weight: .medium)) }
                    ShareMenu(item: event, campaign: campaign)
                }
                .panelRow()
                PanelDivider()
            }
            if let next = campaign.nextEvent(after: today), let start = next.startEpochDay {
                NextEvent(event: next, days: start - today).panelRow()
                PanelDivider()
            }
            dateSharing.panelRow()
        }
        .sensoryFeedback(.selection, trigger: today)
    }

    private var dateSharing: some View {
        HStack(spacing: 12) {
            ViewThatFits(in: .horizontal) {
                Text("Date and moon")
                Text("Date")
            }
            .lineLimit(1)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            ShownToPlayersToggle(isShown: $calendar.isDateShared)
                .accessibilityHint("Shows the date and the moon on every player's page")
        }
    }

    private func move(to day: Int) {
        guard day != calendar.currentEpochDay else { return }
        modelContext.performUndoable("Change Today's Date") { calendar.currentEpochDay = day }
    }
}

private struct NextEvent: View {
    let event: CalendarEvent
    let days: Int

    var body: some View {
        RowLink(to: .event(event.id)) {
            event.name(after: "Next").frame(maxWidth: .infinity, alignment: .leading)
            Text(daysAway(days))
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}

// MARK: - The date and the sky

/// "3 Harvest", between its weekday and its year.
struct DateTitle: View {
    let day: Int
    let calendar: CalendarSystem

    var body: some View {
        let math = calendar.math
        let date = math.components(forEpochDay: day)
        VStack(alignment: .leading, spacing: 2) {
            if let weekday = math.weekdayName(forEpochDay: day) { Text(weekday).font(.subheadline).opacity(0.8) }
            Text("\(date.day) \(math.months[date.monthIndex].name)").font(.story(.largeTitle, weight: .semibold))
            Text(calendar.displayString(forYear: date.year)).font(.subheadline).opacity(0.8)
        }
        .accessibilityElement()
        .accessibilityLabel([math.weekdayName(forEpochDay: day), calendar.displayString(forEpochDay: day)].compactMap { $0 }.formatted(.list(type: .and)))
        .accessibilityAddTraits(.isHeader)
    }
}

/// Each moon with the name of its phase.
struct Sky: View {
    let moons: [Moon]
    let day: Int

    @ScaledMetric(relativeTo: .caption) private var textScale = 1.0

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(moons.sightings(on: day).prefix(3)) { sighting in
                VStack(spacing: 6) {
                    MoonDisc(moon: sighting.moon, day: day, size: moons.count == 1 ? 60 : 36)
                    Text(sighting.name)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .opacity(0.8)
                }
                // Wide enough for "gibbous", and never so wide that it crowds the date.
                .frame(width: (moons.count == 1 ? 96 : 64) * min(textScale, 1.5))
            }
        }
    }
}

/// Yesterday, today and the days to come. A tap moves the campaign there.
private struct DayRibbon: View {
    let calendar: CalendarSystem
    let campaign: Campaign
    let onMove: (Int) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([11, 9, 7, 6, 5], id: \.self) { week(of: $0) }
        }
    }

    private func week(of length: Int) -> some View {
        let today = calendar.currentEpochDay
        let math = calendar.math
        return HStack(spacing: 0) {
            ForEach((today - 1)..<(today - 1 + length), id: \.self) { day in
                let events = campaign.events(on: day)
                Button { onMove(day) } label: {
                    VStack(spacing: 4) {
                        Text(math.weekdayName(forEpochDay: day)?.prefix(2) ?? " ").font(.caption).opacity(0.75)
                        Text("\(math.components(forEpochDay: day).day)").font(.story(.title3, weight: day == today ? .semibold : .regular))
                        Circle().frame(width: 5, height: 5).opacity(events.isEmpty ? 0 : 1)
                    }
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: 64)
                    .background(.white.opacity(day == today ? 0.2 : 0), in: .rect(cornerRadius: 12))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(calendar.displayString(forEpochDay: day))
                .accessibilityValue(events.map(\.name).formatted(.list(type: .and)))
                .accessibilityHint(day == today ? "" : "Moves today's date here")
                .accessibilityAddTraits(day == today ? .isSelected : [])
            }
        }
    }
}
