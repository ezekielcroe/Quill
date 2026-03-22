//
//  CampaignDashboardView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Campaign Dashboard

struct CampaignDashboardView: View {
    @Bindable var campaign: Campaign
    var onNavigate: (SidebarDestination) -> Void = { _ in }
    var onSelectEntity: (UUID) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Campaign header
                VStack(alignment: .leading, spacing: 6) {
                    Text(campaign.name)
                        .font(.title.weight(.bold))
                    if !campaign.campaignDescription.isEmpty {
                        Text(campaign.campaignDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineSpacing(2)
                    }
                }
                .padding(.horizontal, QuillTheme.pageInset)
                .padding(.top, QuillTheme.sectionSpacing)

                // Campaign date advancer
                if let cal = campaign.calendarSystem, !campaign.isReadOnly {
                    CurrentDateAdvancer(campaign: campaign, calendarSystem: cal)
                        .padding(.horizontal, QuillTheme.pageInset)
                }

                // Active clocks
                let activeClocks = campaign.allClocks.filter { !$0.isComplete }.sorted { $0.sortOrder < $1.sortOrder }
                if !activeClocks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Active Clocks", systemImage: "clock.fill")
                                .font(.headline)
                            Spacer()
                            Button("See All") { onNavigate(.clocks) }
                                .font(.caption)
                                .foregroundStyle(.accent)
                        }
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                            spacing: 10
                        ) {
                            ForEach(activeClocks.prefix(6)) { clock in
                                DashboardClockCard(clock: clock)
                            }
                        }
                    }
                    .padding(.horizontal, QuillTheme.pageInset)
                }

                // Recently modified entities
                let recentEntities = campaign.allEntityInstances
                    .sorted { $0.modifiedAt > $1.modifiedAt }
                    .prefix(6)
                if !recentEntities.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Recently Modified", systemImage: "clock.arrow.circlepath")
                            .font(.headline)
                        LazyVGrid(
                            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                            spacing: 10
                        ) {
                            ForEach(Array(recentEntities)) { entity in
                                DashboardEntityCard(entity: entity) {
                                    if let typeID = entity.entityType?.id {
                                        onNavigate(.entityType(typeID))
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            onSelectEntity(entity.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, QuillTheme.pageInset)
                }

                // Get started prompt for new campaigns
                if campaign.allEntityTypes.isEmpty && !campaign.isReadOnly {
                    VStack(spacing: 14) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 36))
                            .foregroundStyle(.tertiary)
                        Text("Get Started")
                            .font(.title3.weight(.semibold))
                        Text("Build your campaign's schema by defining trait groups, then compose them into entity types.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 360)
                            .lineSpacing(2)
                        if campaign.allTraitGroups.isEmpty {
                            Button { onNavigate(.schema) } label: {
                                Label("Create Trait Groups", systemImage: "square.stack.3d.up")
                                    .frame(maxWidth: 240)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.vertical, 30)
                    .frame(maxWidth: .infinity)
                }

                Spacer(minLength: 40)
            }
        }
        .navigationTitle("Dashboard")
        .background(QuillTheme.canvasBackground)
    }
}

// MARK: - Dashboard Entity Card

struct DashboardEntityCard: View {
    let entity: EntityInstance
    let onTap: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                if let et = entity.entityType {
                    EntityTypeBadge(et, size: 32)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(entity.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        if entity.isRetired { RetiredBadge() }
                    }
                    Text(entity.entityType?.name ?? "Unknown")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(12)
            .background(
                colorScheme == .dark
                    ? QuillTheme.parchmentDark
                    : QuillTheme.parchment
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
            )
            .quillCardShadow()
        }
        .buttonStyle(.plain)
        .opacity(entity.isRetired ? 0.6 : 1.0)
    }
}

// MARK: - Current Date Advancer

struct CurrentDateAdvancer: View {
    @Bindable var campaign: Campaign
    let calendarSystem: CalendarSystem

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let current = calendarSystem.currentDate {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Campaign Date")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(current.displayString(in: calendarSystem))
                        .font(.title3.weight(.semibold))
                }
                Spacer()
                HStack(spacing: 6) {
                    Button { retreatDay() } label: {
                        Image(systemName: "chevron.left").frame(width: 28, height: 28)
                    }.buttonStyle(.bordered)
                    Button { advanceDay() } label: {
                        Image(systemName: "chevron.right").frame(width: 28, height: 28)
                    }.buttonStyle(.bordered)
                }
            }
            .padding(16)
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
    }

    private func advanceDay() {
        guard var c = calendarSystem.currentDate else { return }
        let m = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }
        guard let mo = m[safe: c.monthIndex] else { return }
        if c.day < mo.dayCount { c.day += 1 }
        else if c.monthIndex < m.count - 1 { c.monthIndex += 1; c.day = 1 }
        else { c.year += 1; c.monthIndex = 0; c.day = 1 }
        calendarSystem.currentDate = c
        campaign.modifiedAt = Date()
    }

    private func retreatDay() {
        guard var c = calendarSystem.currentDate else { return }
        let m = calendarSystem.months.sorted { $0.sortOrder < $1.sortOrder }
        if c.day > 1 { c.day -= 1 }
        else if c.monthIndex > 0 { c.monthIndex -= 1; c.day = m[safe: c.monthIndex]?.dayCount ?? 1 }
        else if c.year > calendarSystem.startingYear { c.year -= 1; c.monthIndex = m.count - 1; c.day = m.last?.dayCount ?? 1 }
        calendarSystem.currentDate = c
        campaign.modifiedAt = Date()
    }
}