//
//  CampaignWizardView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Campaign Wizard

/// A guided multi-step wizard for creating a new campaign.
/// Walks new users through naming, calendar setup, and schema template selection.
/// Skippable at every step for experienced users.
///
struct CampaignWizardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    // MARK: - Wizard State

    @State private var currentStep: WizardStep = .nameAndCalendar
    @State private var name = ""
    @State private var description = ""
    @State private var useGregorianCalendar = true
    @State private var selectedTemplate: CampaignTemplate = .fantasy
    @State private var createdCampaign: Campaign?

    enum WizardStep: Int, CaseIterable {
        case nameAndCalendar = 0
        case template = 1
        case firstEntity = 2
        case done = 3

        var title: String {
            switch self {
            case .nameAndCalendar: "Name Your Campaign"
            case .template: "Choose a Starting Template"
            case .firstEntity: "Create Your First Entity"
            case .done: "You're All Set"
            }
        }

        var subtitle: String {
            switch self {
            case .nameAndCalendar: "Give your campaign a name and decide on a calendar system."
            case .template: "Pick a genre template to pre-build your schema, or start blank."
            case .firstEntity: "Create one entity to see how properties work."
            case .done: "Your campaign is ready. Start building your world."
            }
        }
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Progress bar
                progressBar
                    .padding(.horizontal, 24)
                    .padding(.top, 16)

                // Step content
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // Step header
                        VStack(alignment: .leading, spacing: 6) {
                            Text(currentStep.title)
                                .font(.title2.weight(.bold))
                            Text(currentStep.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineSpacing(2)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 24)

                        // Step-specific content
                        stepContent
                            .padding(.horizontal, 24)

                        Spacer(minLength: 80)
                    }
                }

                // Navigation buttons
                navigationBar
                    .padding(24)
                    .background(.ultraThinMaterial)
            }
            .navigationTitle("New Campaign")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if currentStep != .done {
                        Button("Skip All") { skipAll() }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 500)
        #endif
    }

    // MARK: - Progress Bar

    private var progressBar: some View {
        HStack(spacing: 4) {
            ForEach(WizardStep.allCases, id: \.rawValue) { step in
                RoundedRectangle(cornerRadius: 2)
                    .fill(step.rawValue <= currentStep.rawValue
                          ? Color.accentColor
                          : Color.accentColor.opacity(0.15))
                    .frame(height: 4)
            }
        }
    }

    // MARK: - Step Content

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case .nameAndCalendar:
            nameAndCalendarStep
        case .template:
            templateStep
        case .firstEntity:
            firstEntityStep
        case .done:
            doneStep
        }
    }

    // MARK: Step 1: Name & Calendar

    private var nameAndCalendarStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Campaign Name")
                    .font(.subheadline.weight(.semibold))
                TextField("e.g. The Dragon's Conquest", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(.body)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Description")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("A brief description (optional)", text: $description, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Calendar System")
                    .font(.subheadline.weight(.semibold))

                HStack(spacing: 12) {
                    CalendarOptionCard(
                        title: "Gregorian",
                        subtitle: "12 months, 7-day weeks",
                        icon: "calendar",
                        isSelected: useGregorianCalendar,
                        onTap: { useGregorianCalendar = true }
                    )
                    CalendarOptionCard(
                        title: "Custom",
                        subtitle: "Define your own",
                        icon: "wand.and.stars",
                        isSelected: !useGregorianCalendar,
                        onTap: { useGregorianCalendar = false }
                    )
                }

                if !useGregorianCalendar {
                    Text("You can fully customize your calendar after creation — number of months, days per month, week length, and more.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Step 2: Template

    private var templateStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(CampaignTemplate.allCases) { template in
                TemplateCard(
                    template: template,
                    isSelected: selectedTemplate == template,
                    onTap: { selectedTemplate = template }
                )
            }
        }
    }

    // MARK: Step 3: First Entity

    @State private var firstEntityName = ""
    @State private var entityCreated = false

    private var firstEntityStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let campaign = createdCampaign,
               let firstType = campaign.allEntityTypes.sorted(by: { $0.sortOrder < $1.sortOrder }).first {

                HStack(spacing: 10) {
                    EntityTypeBadge(firstType, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Creating a \(firstType.name)")
                            .font(.subheadline.weight(.semibold))
                        Text("Give it a name to see how the schema works.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                TextField("e.g. Kael the Wanderer", text: $firstEntityName)
                    .textFieldStyle(.roundedBorder)

                if !entityCreated {
                    Button {
                        createFirstEntity(type: firstType, campaign: campaign)
                    } label: {
                        Label("Create \(firstType.name)", systemImage: "plus.circle.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(firstEntityName.trimmingCharacters(in: .whitespaces).isEmpty)
                } else {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Created! You can fill in the details after setup.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(.green.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else if selectedTemplate == .blank {
                VStack(spacing: 12) {
                    Image(systemName: "doc")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("You chose a blank template — there are no entity types to create from yet. You can define your own schema after setup.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
            }
        }
    }

    // MARK: Step 4: Done

    private var doneStep: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.green)

            if let campaign = createdCampaign {
                VStack(spacing: 8) {
                    Text(campaign.name)
                        .font(.title3.weight(.bold))

                    let stats = [
                        "\(campaign.allTraitGroups.count) trait groups",
                        "\(campaign.allEntityTypes.count) entity types",
                        "\(campaign.allEntityInstances.count) entities",
                    ]
                    Text(stats.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                tipRow(icon: "magnifyingglass", text: "Use ⌘K to quickly find any entity, event, or clock.")
                tipRow(icon: "square.stack.3d.up", text: "Edit your schema anytime under Trait Groups in the sidebar.")
                tipRow(icon: "calendar", text: "Set a current date on the calendar to start tracking time.")
                tipRow(icon: "antenna.radiowaves.left.and.right", text: "Use Share to push your campaign to players at the table.")
            }
            .padding(16)
            .background(QuillTheme.goldAccent.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .frame(maxWidth: .infinity)
    }

    private func tipRow(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(QuillTheme.goldAccent)
                .frame(width: 20)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Navigation Bar

    private var navigationBar: some View {
        HStack {
            if currentStep.rawValue > 0 && currentStep != .done {
                Button("Back") {
                    withAnimation {
                        currentStep = WizardStep(rawValue: currentStep.rawValue - 1) ?? .nameAndCalendar
                    }
                }
                .buttonStyle(.bordered)
            }

            Spacer()

            if currentStep == .done {
                Button {
                    dismiss()
                } label: {
                    Text("Open Campaign")
                        .frame(minWidth: 140)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    advanceStep()
                } label: {
                    Text(currentStep == .firstEntity ? "Finish" : "Next")
                        .frame(minWidth: 80)
                }
                .buttonStyle(.borderedProminent)
                .disabled(currentStep == .nameAndCalendar && name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Step Logic

    private func advanceStep() {
        switch currentStep {
        case .nameAndCalendar:
            withAnimation { currentStep = .template }

        case .template:
            // Create the campaign with the selected template
            createCampaign()
            withAnimation { currentStep = .firstEntity }

        case .firstEntity:
            withAnimation { currentStep = .done }

        case .done:
            dismiss()
        }
    }

    private func skipAll() {
        if createdCampaign == nil {
            createCampaign()
        }
        dismiss()
    }

    private func createCampaign() {
        let campaign = Campaign(
            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled Campaign" : name.trimmingCharacters(in: .whitespaces),
            description: description
        )
        modelContext.insert(campaign)

        // Calendar
        if useGregorianCalendar {
            let calendar = CalendarSystem.gregorian()
            calendar.campaign = campaign
            campaign.calendarSystem = calendar
            modelContext.insert(calendar)
        }

        // Event types
        for preset in EventType.defaultPresets() {
            preset.campaign = campaign
            modelContext.insert(preset)
        }

        // Apply schema template
        selectedTemplate.apply(to: campaign, context: modelContext)

        createdCampaign = campaign
    }

    private func createFirstEntity(type: EntityType, campaign: Campaign) {
        let trimmed = firstEntityName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }

        let entity = EntityInstance(name: trimmed, entityType: type, campaign: campaign)
        modelContext.insert(entity)
        entityCreated = true
    }
}

// MARK: - Calendar Option Card

struct CalendarOptionCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(isSelected ? .accent : .secondary)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isSelected ? Color.accentColor : QuillTheme.warmBorder, lineWidth: isSelected ? 2 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Template Card

struct TemplateCard: View {
    let template: CampaignTemplate
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 16) {
                Image(systemName: template.iconName)
                    .font(.title2)
                    .foregroundStyle(Color(hex: template.accentHex))
                    .frame(width: 40, height: 40)
                    .background(Color(hex: template.accentHex).opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 4) {
                    Text(template.rawValue)
                        .font(.body.weight(.semibold))
                    Text(template.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineSpacing(1)
                }

                Spacer()

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? .accent : .secondary.opacity(0.3))
            }
            .padding(16)
            .background(isSelected ? Color.accentColor.opacity(0.05) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: QuillTheme.cardRadius))
            .overlay(
                RoundedRectangle(cornerRadius: QuillTheme.cardRadius)
                    .strokeBorder(isSelected ? Color.accentColor : QuillTheme.warmBorder, lineWidth: isSelected ? 2 : 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}
