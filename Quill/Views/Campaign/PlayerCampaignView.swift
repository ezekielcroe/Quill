//
//  PlayerCampaignView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Player Campaign View

/// A simplified, single-column layout for campaigns received via P2P.
/// Replaces the three-column ContentView when campaign.isReadOnly == true.
/// Focused on browsing — no sidebar, no schema, no settings overhead.
///
/// Integration: In RootView, branch on campaign source:
/// ```swift
/// if let campaign = activeCampaign {
///     if campaign.isReadOnly {
///         PlayerCampaignView(campaign: campaign, onClose: { activeCampaign = nil })
///     } else {
///         ContentView(campaign: campaign, onClose: { activeCampaign = nil })
///     }
/// }
/// ```

struct PlayerCampaignView: View {
    @Bindable var campaign: Campaign
    var onClose: () -> Void

    @State private var searchText = ""

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                    // Source banner
                    receivedBanner

                    // Campaign header
                    campaignHeader

                    // Current date
                    if let cal = campaign.calendarSystem, let current = cal.currentDate {
                        currentDateCard(cal: cal, date: current)
                    }

                    // "What's New" section
                    whatsNewSection

                    // Entity types as browsable cards
                    entityTypesSection

                    // Recent events timeline
                    recentEventsSection

                    // Active clocks
                    activeClocksSection

                    Spacer(minLength: 40)
                }
                .padding(.horizontal, QuillTheme.pageInset)
            }
            .navigationTitle(campaign.name)
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .navigation) {
                    Button { onClose() } label: {
                        Label("All Campaigns", systemImage: "chevron.left")
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search entities, events...")
            .background(QuillTheme.canvasBackground)
        }
    }

    // MARK: - Received Banner

    private var receivedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye")
                .font(.caption)
                .foregroundStyle(.blue)

            VStack(alignment: .leading, spacing: 2) {
                if let host = campaign.sourceHostName {
                    Text("Shared by \(host)")
                        .font(.caption.weight(.medium))
                } else {
                    Text("Received Campaign")
                        .font(.caption.weight(.medium))
                }
                Text("Last updated \(campaign.modifiedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "lock.fill")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .background(.blue.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.blue.opacity(0.15), lineWidth: 0.5)
        )
    }

    // MARK: - Campaign Header

    private var campaignHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(campaign.name)
                .font(.title.weight(.bold))
            if !campaign.campaignDescription.isEmpty {
                Text(campaign.campaignDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
            HStack(spacing: 16) {
                statLabel("\(campaign.allEntityInstances.count)", label: "Entities")
                statLabel("\(campaign.allEvents.count)", label: "Events")
                statLabel("\(campaign.allClocks.filter { !$0.isComplete }.count)", label: "Active Clocks")
            }
            .padding(.top, 4)
        }
    }

    private func statLabel(_ value: String, label: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.title3.weight(.bold))
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Current Date Card

    private func currentDateCard(cal: CalendarSystem, date: CalendarDate) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max.fill")
                .foregroundStyle(.orange)
                .font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                Text("Campaign Date")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(date.displayString(in: cal))
                    .font(.headline)
            }
            Spacer()
        }
        .padding(14)
        .background(.orange.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(.orange.opacity(0.15), lineWidth: 0.5)
        )
    }

    // MARK: - What's New

    @ViewBuilder
    private var whatsNewSection: some View {
        let recentlyModified = campaign.allEntityInstances
            .filter { isRecentlyUpdated($0) }
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(5)

        if !recentlyModified.isEmpty {
            SectionCard(title: "Recently Updated", icon: "sparkles", accentColor: .blue) {
                ForEach(Array(recentlyModified)) { entity in
                    NavigationLink {
                        PlayerEntityDetailView(entity: entity, campaign: campaign)
                    } label: {
                        HStack(spacing: 10) {
                            if let type = entity.entityType {
                                EntityTypeBadge(type, size: 28)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entity.name)
                                    .font(.subheadline.weight(.medium))
                                Text(entity.entityType?.name ?? "")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(entity.modifiedAt.formatted(date: .omitted, time: .shortened))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Consider entities updated within the last hour as "recent."
    private func isRecentlyUpdated(_ entity: EntityInstance) -> Bool {
        entity.modifiedAt > Date().addingTimeInterval(-3600)
    }

    // MARK: - Entity Types

    private var entityTypesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Explore")
                .font(.headline)

            let types = campaign.allEntityTypes.sorted { $0.sortOrder < $1.sortOrder }
            ForEach(types) { type in
                NavigationLink {
                    PlayerEntityListView(campaign: campaign, entityType: type)
                } label: {
                    HStack(spacing: 14) {
                        EntityTypeBadge(type, size: 40)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(type.name)
                                .font(.body.weight(.semibold))
                            Text("\(type.allInstances.filter { !$0.isRetired }.count) active")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(
                        colorScheme == .dark
                            ? QuillTheme.parchmentDark
                            : QuillTheme.parchment
                    )
                    .clipShape(RoundedRectangle(cornerRadius: QuillTheme.cardRadius))
                    .overlay(
                        RoundedRectangle(cornerRadius: QuillTheme.cardRadius)
                            .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
                    )
                    .quillCardShadow()
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Recent Events

    @ViewBuilder
    private var recentEventsSection: some View {
        let recentEvents = campaign.allEvents
            .sorted { ($0.startDate?.year ?? 0, $0.startDate?.monthIndex ?? 0, $0.startDate?.day ?? 0)
                > ($1.startDate?.year ?? 0, $1.startDate?.monthIndex ?? 0, $1.startDate?.day ?? 0) }
            .prefix(5)

        if !recentEvents.isEmpty {
            SectionCard(title: "Recent Events", icon: "calendar") {
                ForEach(Array(recentEvents.enumerated()), id: \.element.id) { index, event in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top, spacing: 10) {
                            if let eventType = event.resolvedEventType(in: campaign) {
                                Circle()
                                    .fill(Color(hex: eventType.colorHex))
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 5)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(event.name)
                                    .font(.subheadline.weight(.medium))
                                if let start = event.startDate {
                                    Text(start.displayString(in: campaign.calendarSystem))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if !event.eventDescription.isEmpty {
                                    Text(event.eventDescription)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(2)
                                }
                            }
                        }
                        .padding(.vertical, 6)
                        if index < recentEvents.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Active Clocks

    @ViewBuilder
    private var activeClocksSection: some View {
        let activeClocks = campaign.allClocks.filter { !$0.isComplete }
        if !activeClocks.isEmpty {
            SectionCard(title: "Active Clocks (\(activeClocks.count))", icon: "clock.fill") {
                ForEach(activeClocks.sorted(by: { $0.sortOrder < $1.sortOrder })) { clock in
                    HStack(spacing: 10) {
                        ClockFace(fills: clock.segmentFills, total: clock.totalSegments, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(clock.name)
                                .font(.subheadline.weight(.medium))
                            Text("\(clock.filledCount)/\(clock.totalSegments)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}

// MARK: - Player Entity List View

/// A simple list of entities for a given type, read-only.
struct PlayerEntityListView: View {
    let campaign: Campaign
    let entityType: EntityType

    var body: some View {
        List {
            let active = entityType.allInstances
                .filter { !$0.isRetired }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            ForEach(active) { entity in
                NavigationLink {
                    PlayerEntityDetailView(entity: entity, campaign: campaign)
                } label: {
                    HStack(spacing: 10) {
                        EntityTypeBadge(entityType, size: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entity.name)
                                .font(.body.weight(.medium))
                            if !entity.instanceDescription.isEmpty {
                                Text(entity.instanceDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            let retired = entityType.allInstances.filter { $0.isRetired }
            if !retired.isEmpty {
                Section("\(retired.count) Retired") {
                    ForEach(retired.sorted { $0.name < $1.name }) { entity in
                        NavigationLink {
                            PlayerEntityDetailView(entity: entity, campaign: campaign)
                        } label: {
                            HStack(spacing: 10) {
                                Text(entity.name)
                                    .font(.body)
                                    .foregroundStyle(.secondary)
                                RetiredBadge()
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(entityType.name)
    }
}

// MARK: - Player Entity Detail View (Read-Only)

/// A read-only entity detail view for players.
/// Shows all party-visible trait groups and property values,
/// but no editing controls.
struct PlayerEntityDetailView: View {
    let entity: EntityInstance
    let campaign: Campaign

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // Header
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 14) {
                        if let entityType = entity.entityType {
                            EntityTypeBadge(entityType, size: 48)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entity.name)
                                .font(.title2.weight(.bold))
                            HStack(spacing: 8) {
                                if let typeName = entity.entityType?.name {
                                    Text(typeName)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                if entity.isRetired {
                                    RetiredBadge()
                                }
                            }
                        }
                        Spacer()
                    }
                    if !entity.instanceDescription.isEmpty {
                        Text(entity.instanceDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 16)

                Divider()

                // Visible trait group cards
                if let entityType = entity.entityType {
                    let traitGroups = entityType.resolvedTraitGroups(from: campaign)

                    ForEach(traitGroups) { group in
                        let visibility = entity.effectiveVisibility(for: group)
                        // Only show party-visible groups
                        if visibility == .partyVisible {
                            playerTraitGroupCard(group)
                        }
                    }
                }

                // Timeline
                playerTimelineCard

                Spacer(minLength: 40)
            }
            .padding(.horizontal, QuillTheme.pageInset)
        }
        .navigationTitle(entity.name)
        .background(QuillTheme.canvasBackground)
    }

    @ViewBuilder
    private func playerTraitGroupCard(_ group: TraitGroup) -> some View {
        let properties = group.sortedProperties.filter { $0.visibility == .partyVisible }

        if !properties.isEmpty {
            SectionCard(title: group.name) {
                ForEach(Array(properties.enumerated()), id: \.element.id) { index, def in
                    PropertyRow(showDivider: index < properties.count - 1) {
                        playerPropertyRow(def)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func playerPropertyRow(_ def: PropertyDefinition) -> some View {
        let value = entity.value(for: def)
        HStack {
            Text(def.name)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(displayValue(def: def, value: value))
                .font(.subheadline.weight(.medium))
        }
    }

    private func displayValue(def: PropertyDefinition, value: PropertyValue?) -> String {
        if def.propertyType == .computed, let formula = def.formula {
            return ComputedPropertyEvaluator.displayString(
                formula: formula,
                entity: entity,
                campaign: campaign
            )
        }
        return value?.displayString ?? "—"
    }

    @ViewBuilder
    private var playerTimelineCard: some View {
        let linkedEvents = campaign.allEvents
            .filter { $0.entityReferenceIDs.contains(entity.id) }
            .sorted { a, b in
                guard let ad = a.startDate else { return false }
                guard let bd = b.startDate else { return true }
                if ad.year != bd.year { return ad.year < bd.year }
                if ad.monthIndex != bd.monthIndex { return ad.monthIndex < bd.monthIndex }
                return ad.day < bd.day
            }

        if !linkedEvents.isEmpty {
            SectionCard(title: "Timeline (\(linkedEvents.count))", icon: "calendar.badge.clock") {
                ForEach(Array(linkedEvents.enumerated()), id: \.element.id) { index, event in
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(event.name)
                                .font(.subheadline.weight(.medium))
                            if let start = event.startDate {
                                Text(start.displayString(in: campaign.calendarSystem))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if !event.eventDescription.isEmpty {
                                Text(event.eventDescription)
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(3)
                            }
                        }
                        .padding(.vertical, 6)
                        if index < linkedEvents.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
        }
    }
}
