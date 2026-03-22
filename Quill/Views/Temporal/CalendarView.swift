import SwiftUI
import SwiftData

// MARK: - Calendar View

struct CalendarView: View {
    @Bindable var campaign: Campaign
    @Binding var selectedDay: CalendarDate?
    @Environment(\.modelContext) private var modelContext

    @State private var viewMonth: Int = 0
    @State private var viewYear: Int = 1
    @State private var showingNewEvent = false
    @State private var showingCalendarSetup = false
    @State private var filterEventTypeID: UUID? = nil
    @State private var hasInitialized = false
    @State private var showingEventTypeManager = false

    var body: some View {
        Group {
            if let cal = campaign.calendarSystem {
                calendarContent(cal)
            } else {
                noCalendarView
            }
        }
        .navigationTitle("Calendar")
        .toolbar {
            if campaign.calendarSystem != nil {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { jumpToToday() } label: {
                        Label("Today", systemImage: "sun.max.fill")
                    }
                    .help("Jump to the current campaign date")

                    Button { showingNewEvent = true } label: {
                        Label("New Event", systemImage: "plus")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Menu {
                        Button { showingCalendarSetup = true } label: {
                            Label("Calendar Settings", systemImage: "gearshape")
                        }
                        Button { showingEventTypeManager = true } label: {
                            Label("Event Types", systemImage: "tag")
                        }
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
        }
        .sheet(isPresented: $showingNewEvent) {
            if let cal = campaign.calendarSystem {
                EventEditorView(campaign: campaign, calendarSystem: cal, event: nil)
            }
        }
        .sheet(isPresented: $showingCalendarSetup) {
            CalendarSetupView(campaign: campaign)
        }
        .sheet(isPresented: $showingEventTypeManager) {
            EventTypeManagerView(campaign: campaign)
        }
        .onAppear {
            if !hasInitialized {
                jumpToToday()
                hasInitialized = true
            }
        }
    }

    private func jumpToToday() {
        guard let cal = campaign.calendarSystem, let current = cal.currentDate else { return }
        viewMonth = current.monthIndex
        viewYear = current.year
        selectedDay = current
    }

    // MARK: - Calendar Content

    @ViewBuilder
    private func calendarContent(_ cal: CalendarSystem) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                HintBanner.calendar
                    .padding(.horizontal)
                if let current = cal.currentDate {
                    HStack(spacing: 10) {
                        Image(systemName: "sun.max.fill").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Campaign Date").font(.caption).foregroundStyle(.secondary)
                            Text(current.displayString(in: cal)).font(.headline)
                        }
                        Spacer()
                        if !campaign.isReadOnly {
                            HStack(spacing: 4) {
                                Button { retreatCampaignDay(cal) } label: {
                                    Image(systemName: "chevron.left").frame(width: 24, height: 24)
                                }.buttonStyle(.bordered).controlSize(.small)
                                Button { advanceCampaignDay(cal) } label: {
                                    Image(systemName: "chevron.right").frame(width: 24, height: 24)
                                }.buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                    }
                    .padding(12)
                    .background(.orange.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.orange.opacity(0.2), lineWidth: 0.5))
                    .padding(.horizontal)
                    .padding(.top, 8)
                }

                // Month / Year navigation
                monthYearNavigator(cal)

                // Calendar grid
                calendarGrid(cal)

                // Events for this month
                monthEventsList(cal)
            }
            .padding(.bottom, 20)
        }
    }

    // MARK: - Month / Year Navigator

    @ViewBuilder
    private func monthYearNavigator(_ cal: CalendarSystem) -> some View {
        let months = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        VStack(spacing: 6) {
            // Year row
            HStack {
                Button { viewYear -= 1 } label: {
                    Image(systemName: "chevron.backward.2")
                }.buttonStyle(.plain)

                Spacer()
                Text("Year \(viewYear) \(cal.epochName)")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Spacer()

                Button { viewYear += 1 } label: {
                    Image(systemName: "chevron.forward.2")
                }.buttonStyle(.plain)
            }.padding(.horizontal, 24)

            // Month row
            HStack {
                Button {
                    if viewMonth > 0 { viewMonth -= 1 }
                    else { viewMonth = months.count - 1; viewYear -= 1 }
                } label: {
                    Image(systemName: "chevron.left").font(.title3)
                }.buttonStyle(.plain)

                Spacer()
                if let month = months[safe: viewMonth] {
                    Text(month.name).font(.title2.weight(.bold))
                }
                Spacer()

                Button {
                    if viewMonth < months.count - 1 { viewMonth += 1 }
                    else { viewMonth = 0; viewYear += 1 }
                } label: {
                    Image(systemName: "chevron.right").font(.title3)
                }.buttonStyle(.plain)
            }.padding(.horizontal, 24)
        }
    }

    // MARK: - Calendar Grid

    @ViewBuilder
    private func calendarGrid(_ cal: CalendarSystem) -> some View {
        let months = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        let weekDays = cal.weekDays.sorted { $0.sortOrder < $1.sortOrder }
        let weekLength = max(weekDays.count, 1)

        if let month = months[safe: viewMonth] {
            VStack(spacing: 4) {
                if !weekDays.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: weekLength), spacing: 4) {
                        ForEach(weekDays) { day in
                            Text(String(day.name.prefix(3)))
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }

                let startOffset = dayOffset(for: viewMonth, year: viewYear, cal: cal)
                let totalCells = startOffset + month.dayCount
                let rows = weekLength > 0 ? (totalCells + weekLength - 1) / weekLength : month.dayCount

                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: weekLength), spacing: 4) {
                    ForEach(0..<(rows * weekLength), id: \.self) { cellIndex in
                        let dayNumber = cellIndex - startOffset + 1
                        if dayNumber >= 1 && dayNumber <= month.dayCount {
                            let eventsOnDay = eventsForDay(dayNumber, monthIndex: viewMonth, year: viewYear)
                            let isCurrent = isCurrentDay(dayNumber, monthIndex: viewMonth, year: viewYear, cal: cal)
                            let dayDate = CalendarDate(year: viewYear, monthIndex: viewMonth, day: dayNumber)
                            let isSelected = selectedDay == dayDate

                            CalendarDayCell(
                                day: dayNumber,
                                hasEvents: !eventsOnDay.isEmpty,
                                isCurrentDay: isCurrent,
                                isSelected: isSelected
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                selectedDay = dayDate
                            }
                        } else {
                            Color.clear.frame(height: 40)
                        }
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    // MARK: - Month Events List

    @ViewBuilder
    private func monthEventsList(_ cal: CalendarSystem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Events This Month").font(.headline)
                Spacer()
                Picker("Filter", selection: $filterEventTypeID) {
                    Text("All").tag(UUID?.none)
                    ForEach(campaign.sortedEventTypes) { et in
                        Label(et.name, systemImage: et.iconName).tag(UUID?.some(et.id))
                    }
                }
                .frame(maxWidth: 200)
            }

            let monthEvents = eventsForMonth(viewMonth, year: viewYear)
                .filter { filterEventTypeID == nil || $0.eventTypeID == filterEventTypeID }
                .sorted { ($0.startDate?.day ?? 0) < ($1.startDate?.day ?? 0) }

            if monthEvents.isEmpty {
                Text("No events this month")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(monthEvents) { event in
                    Button {
                        // Select the event's day to show it in the inspector
                        if let start = event.startDate {
                            selectedDay = start
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            EventTypeBadge(event.resolvedEventType(in: campaign))
                                .frame(width: 8, height: 8)
                                .padding(.top, 6)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(event.name).font(.subheadline.weight(.medium))
                                    Spacer()
                                    if let start = event.startDate {
                                        Text("Day \(start.day)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if !event.eventDescription.isEmpty {
                                    Text(event.eventDescription).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(isEventDaySelected(event) ? Color.accentColor.opacity(0.06) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal)
    }

    private func isEventDaySelected(_ event: CalendarEvent) -> Bool {
        guard let start = event.startDate, let sel = selectedDay else { return false }
        return start.year == sel.year && start.monthIndex == sel.monthIndex && start.day == sel.day
    }

    // MARK: - No Calendar

    private var noCalendarView: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("No Calendar System").font(.title2.weight(.semibold))
            Text("Define a calendar to track the passage of time in your campaign world.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Set Up Calendar") { showingCalendarSetup = true }
                .buttonStyle(.borderedProminent)
        }.padding()
    }

    // MARK: - Helpers

    private func dayOffset(for monthIndex: Int, year: Int, cal: CalendarSystem) -> Int {
        guard !cal.weekDays.isEmpty else { return 0 }
        let months = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        var totalDays = (year - cal.startingYear) * cal.totalDaysInYear
        for i in 0..<monthIndex { if let m = months[safe: i] { totalDays += m.dayCount } }
        return totalDays % cal.weekLength
    }

    private func isCurrentDay(_ day: Int, monthIndex: Int, year: Int, cal: CalendarSystem) -> Bool {
        guard let current = cal.currentDate else { return false }
        return current.year == year && current.monthIndex == monthIndex && current.day == day
    }

    private func eventsForDay(_ day: Int, monthIndex: Int, year: Int) -> [CalendarEvent] {
        campaign.allEvents.filter { e in
            guard let s = e.startDate else { return false }
            return s.year == year && s.monthIndex == monthIndex && s.day == day
        }
    }

    private func eventsForMonth(_ monthIndex: Int, year: Int) -> [CalendarEvent] {
        campaign.allEvents.filter { e in
            guard let s = e.startDate else { return false }
            return s.year == year && s.monthIndex == monthIndex
        }
    }

    private func advanceCampaignDay(_ cal: CalendarSystem) {
        guard var c = cal.currentDate else { return }
        let m = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        guard let mo = m[safe: c.monthIndex] else { return }
        if c.day < mo.dayCount { c.day += 1 } else if c.monthIndex < m.count - 1 { c.monthIndex += 1; c.day = 1 } else { c.year += 1; c.monthIndex = 0; c.day = 1 }
        cal.currentDate = c; campaign.modifiedAt = Date()
    }

    private func retreatCampaignDay(_ cal: CalendarSystem) {
        guard var c = cal.currentDate else { return }
        let m = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        if c.day > 1 { c.day -= 1 } else if c.monthIndex > 0 { c.monthIndex -= 1; c.day = m[safe: c.monthIndex]?.dayCount ?? 1 } else if c.year > cal.startingYear { c.year -= 1; c.monthIndex = m.count - 1; c.day = m.last?.dayCount ?? 1 }
        cal.currentDate = c; campaign.modifiedAt = Date()
    }
}

// MARK: - Calendar Day Cell

struct CalendarDayCell: View {
    let day: Int
    let hasEvents: Bool
    let isCurrentDay: Bool
    let isSelected: Bool

    var body: some View {
        ZStack {
            // Selection ring
            if isSelected && !isCurrentDay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .frame(width: 36, height: 36)
            }
            // Current day filled circle
            if isCurrentDay {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 34, height: 34)
            }
            VStack(spacing: 1) {
                Text("\(day)")
                    .font(.caption.weight(isSelected ? .bold : .regular))
                    .foregroundStyle(isCurrentDay ? .white : isSelected ? .accentColor : .primary)
                if hasEvents {
                    Circle()
                        .fill(isCurrentDay ? .white : .accentColor)
                        .frame(width: 4, height: 4)
                }
            }
        }
        .frame(width: 40, height: 40)
    }
}

// MARK: - Safe Array Index

extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
