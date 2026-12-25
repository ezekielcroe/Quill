import SwiftData
import SwiftUI

// MARK: - List

struct CampaignListView: View {
    let campaigns: [Campaign]
    let onOpen: (Campaign) -> Void

    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            CardPage { fold in
                CardColumns(narrowest: 300, fold: fold) {
                    ForEach(campaigns) { CampaignCover(campaign: $0, onOpen: onOpen) }
                }
            }
            .navigationTitle("Campaigns")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New Campaign", systemImage: "plus") { isAdding = true }
                }
            }
            .sheet(isPresented: $isAdding) { NewCampaignSheet(onCreate: onOpen) }
            .overlay {
                if campaigns.isEmpty {
                    EmptyHint(icon: "book.closed", title: "No campaigns yet",
                              message: "A campaign holds the calendar, threads and handouts for one table.") {
                        Button("Create Campaign") { isAdding = true }.filledButton()
                    }
                }
            }
        }
    }
}

/// A campaign as the cover of a book, under the moon it has today.
private struct CampaignCover: View {
    let campaign: Campaign
    let onOpen: (Campaign) -> Void

    @State private var isConfirming = false

    var body: some View {
        let calendar = campaign.usableCalendar
        Button { onOpen(campaign) } label: {
            NightCard {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(campaign.name).font(.story(.title2, weight: .semibold))
                        if let calendar {
                            Text(calendar.displayString(forEpochDay: calendar.currentEpochDay)).font(.subheadline).opacity(0.8)
                        }
                    }
                    Spacer(minLength: 0)
                    if let calendar, let moon = calendar.moons.first { MoonDisc(moon: moon, day: calendar.currentEpochDay, size: 48) }
                }
                .padding(16)
                .frame(minHeight: 96, alignment: .top)
            } content: {
                VStack(alignment: .leading, spacing: 8) {
                    if !campaign.campaignDescription.isEmpty {
                        Text(campaign.campaignDescription).font(.story(.body)).lineLimit(3)
                    }
                    if let today = calendar?.currentEpochDay, let next = campaign.nextEvent(after: today), let start = next.startEpochDay {
                        next.name(after: daysAway(start - today))
                    }
                    Text("Opened \(campaign.openedAt.formatted(date: .abbreviated, time: .shortened))")
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(16)
            }
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(.row)
        .contextMenu {
            Button("Delete…", systemImage: "trash", role: .destructive) { isConfirming = true }
        }
        .campaignDeletion(of: campaign, isConfirming: $isConfirming)
    }
}

// MARK: - New

struct NewCampaignSheet: View {
    let onCreate: (Campaign) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var starter: StarterSet?
    @State private var plan = CalendarPlan()

    var body: some View {
        NavigationStack {
            PageForm {
                Section {
                    NewNameField(name: $name)
                    Picker("Game", selection: $starter) {
                        Text("Any other game").tag(StarterSet?.none)
                        ForEach(StarterSet.all) { Text($0.name).tag(Optional($0)) }
                    }
                } footer: {
                    Text(starter?.summary ?? "Starts empty. You can add stats, tracks and tags as you need them.")
                }
                CalendarPlanSection(plan: $plan)
            }
            .navigationTitle("New Campaign")
            .sheetButtons("Create", isDisabled: name.trimmed.isEmpty, action: create)
            // Each game has its usual calendar, which can still be changed.
            .onChange(of: starter) { plan = starter?.calendar ?? CalendarPlan() }
        }
        .sheetSize(width: 460, height: 520)
    }

    private func create() {
        let campaign = Campaign(name: name.trimmed)
        modelContext.performUndoable("New Campaign") {
            modelContext.insert(campaign)
            campaign.calendarSystem = plan.makeCalendar()
            starter?.fill(campaign)
        }
        dismiss()
        onCreate(campaign)
    }
}

private struct CalendarPlanSection: View {
    @Binding var plan: CalendarPlan

    var body: some View {
        Section {
            Picker("Months", selection: months) {
                Text("January to December").tag(CalendarPlan.Months.earth)
                Text("My own").tag(CalendarPlan.Months.even)
            }
            if plan.months == .even {
                Stepper("\(plan.monthCount) months", value: $plan.monthCount, in: 1...30)
                Stepper("\(plan.daysPerMonth) days in a month", value: $plan.daysPerMonth, in: 1...100)
                Stepper("\(plan.daysPerWeek) days in a week", value: $plan.daysPerWeek, in: 2...14)
            }
            PlanYearField(year: $plan.firstYear).fieldLabel("First year")
            Toggle("Leap years", isOn: $plan.hasLeapYears)
            if plan.months == .even, plan.hasLeapYears {
                Stepper("Every \(plan.leapYearEvery) years", value: $plan.leapYearEvery, in: LeapYears.limits)
            }
            Toggle("Moon phases", isOn: $plan.hasMoon)
            if plan.months == .even, plan.hasMoon {
                Stepper("\(plan.moonCycle) days from new moon to new moon", value: $plan.moonCycle, in: 8...1000)
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text(explanation)
        }
    }

    private var explanation: String {
        switch (plan.months, plan.hasLeapYears) {
        case (.earth, true):
            "Weekdays match actual dates." + (plan.hasMoon ? " The moon is right to within a day or so." : "")
        case (.earth, false):
            "Without leap years, weekdays drift away from actual dates."
        case (.even, let hasLeapYears):
            "Name your months and weekdays in Settings, where each month can also have its own length."
                + (hasLeapYears ? " The leap day is the last day of the year unless you move it." : "")
        }
    }

    /// Choosing the other kind brings its usual first year and leap years.
    private var months: Binding<CalendarPlan.Months> {
        Binding(get: { plan.months }, set: { plan = CalendarPlan(months: $0) })
    }
}

/// The year as it is typed, because Create can be tapped before the GM leaves
/// the field.
private struct PlanYearField: View {
    @Binding var year: Int

    /// What is typed, while it isn't yet the number it stands for.
    @State private var draft: String?

    var body: some View {
        TextField("First year", text: Binding(get: { draft ?? YearField.format.format(year) }, set: type))
            .numberEntry(width: 64)
    }

    private func type(_ typed: String) {
        let tidied = YearField.format.tidy(typed, within: CalendarMath.yearLimits)
        if let tidied, let new = Int(tidied) { year = new }
        draft = tidied == typed ? nil : typed
    }
}
