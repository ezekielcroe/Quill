import SwiftData
import SwiftUI

struct CalendarView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @State private var viewedMonth: CalendarComponents?
    @State private var selectedDay: Int?
    @State private var isAddingEvent = false
    @State private var isShowingArchived = false
    @State private var fold: Fold?

    var body: some View {
        Group {
            if let calendar = campaign.usableCalendar {
                let month = calendar.math.month(viewedMonth ?? calendar.math.components(forEpochDay: calendar.currentEpochDay))
                let day = selectedDay ?? calendar.currentEpochDay
                TwoPanes(narrowest: 360, share: 0.56, gap: 0, fold: fold) {
                    ScrollView {
                        MonthCard(month: month, calendar: calendar, events: datedEvents,
                                  isShort: isShort, viewedMonth: $viewedMonth, selectedDay: $selectedDay)
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 20)
                            .padding(.vertical, isShort ? 8 : 20)
                    }
                    PageForm {
                        DaySection(day: day, calendar: calendar, campaign: campaign,
                                   events: datedEvents.filter { $0.happens(on: day) })
                        otherEvents
                    }
                }
                .readFold($fold)
            } else {
                PageForm {
                    EmptyHint(icon: "calendar.badge.exclamationmark", title: "No months yet",
                              message: "Give your calendar some months in Settings, and events can have dates.") {
                        Button("Open Settings") { router.root = .settings }
                    }
                    .listRowBackground(Color.clear)
                    otherEvents
                }
            }
        }
        .background(.page)
        .navigationTitle("Calendar")
        .toolbarTitleDisplayMode(isShort ? .inline : .automatic)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Event", systemImage: "plus") { isAddingEvent = true }
            }
            ShowArchivedItem(isOn: $isShowingArchived)
        }
        .sheet(isPresented: $isAddingEvent) {
            NewEventSheet(campaign: campaign, day: dayForNewEvent) {
                router.open(.event($0.id))
            }
        }
    }

    /// Bent like a laptop, a phone has half its height for the month.
    private var isShort: Bool { fold?.isUpright == false }

    @ViewBuilder private var otherEvents: some View {
        EventSection(title: "No date", events: events.filter { !$0.isArchived && $0.startEpochDay == nil }, campaign: campaign)
        if isShowingArchived {
            EventSection(title: "Archived", events: events.filter(\.isArchived), campaign: campaign)
        }
    }

    /// Nil until the calendar has months to put a date in.
    private var dayForNewEvent: Int? {
        campaign.usableCalendar.map { selectedDay ?? $0.currentEpochDay }
    }

    private var events: [CalendarEvent] { campaign.allEvents.inOrder }
    private var datedEvents: [CalendarEvent] { events.filter(\.isOnCalendar) }
}

// MARK: - Day

private struct DaySection: View {
    let day: Int
    let calendar: CalendarSystem
    let campaign: Campaign
    let events: [CalendarEvent]

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(calendar.displayString(forEpochDay: day)).font(.story(.headline, weight: .semibold))
                    DayDetails(day: day, calendar: calendar)
                }
                Spacer()
                if calendar.currentEpochDay == day {
                    Text("Today").foregroundStyle(.secondary)
                } else {
                    Button("Set as Today") {
                        modelContext.performUndoable("Change Today's Date") { calendar.currentEpochDay = day }
                    }
                    .buttonStyle(.borderless)
                    .tapTarget()
                }
            }
            if events.isEmpty { Text("Nothing on this day").foregroundStyle(.secondary) }
            ForEach(events) { EventRow(event: $0, campaign: campaign) }
        }
    }
}

private struct EventSection: View {
    let title: String
    let events: [CalendarEvent]
    let campaign: Campaign

    var body: some View {
        if !events.isEmpty {
            Section(title) {
                ForEach(events) { EventRow(event: $0, campaign: campaign) }
            }
        }
    }
}
