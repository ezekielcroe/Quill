//
//  QuickSwitcherView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Quick Switcher (⌘K)

/// A spotlight-style search overlay for instantly navigating to any record in the campaign.
/// Invoked via ⌘K on macOS or a floating action button on iOS.
struct QuickSwitcherView: View {
    let campaign: Campaign
    let router: NavigationRouter
    @Binding var isPresented: Bool

    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        ZStack {
            // Dimmed backdrop
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            VStack(spacing: 0) {
                Spacer()
                    .frame(maxHeight: 120)

                // Search panel
                VStack(spacing: 0) {
                    // Search input
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.title3)
                            .foregroundStyle(.secondary)

                        TextField("Jump to...", text: $query)
                            .font(.title3)
                            .textFieldStyle(.plain)
                            .focused($isSearchFocused)
                            .onSubmit { selectCurrent() }

                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }

                        #if os(macOS)
                        Text("esc")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.fill.quaternary)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                        #endif
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)

                    Divider()

                    // Results
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                if query.isEmpty {
                                    recentsSection
                                } else {
                                    let results = searchResults
                                    if results.isEmpty {
                                        noResultsView
                                    } else {
                                        ForEach(Array(results.enumerated()), id: \.element.id) { index, result in
                                            QuickSwitcherRow(
                                                result: result,
                                                isHighlighted: index == selectedIndex
                                            )
                                            .id(index)
                                            .contentShape(Rectangle())
                                            .onTapGesture {
                                                select(result)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .frame(maxHeight: 360)
                        .onChange(of: selectedIndex) { _, newValue in
                            withAnimation(.easeOut(duration: 0.1)) {
                                proxy.scrollTo(newValue, anchor: .center)
                            }
                        }
                    }
                }
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .quillCardShadow()
                .frame(maxWidth: 540)
                .padding(.horizontal, 24)

                Spacer()
            }
        }
        .onAppear {
            selectedIndex = 0
            isSearchFocused = true
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        #if os(macOS)
        .onKeyPress(.upArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
        #endif
    }

    // MARK: - Recents

    @ViewBuilder
    private var recentsSection: some View {
        let recent = campaign.allEntityInstances
            .sorted { $0.modifiedAt > $1.modifiedAt }
            .prefix(8)

        if !recent.isEmpty {
            SwitcherSectionHeader(title: "Recent")

            ForEach(Array(recent.enumerated()), id: \.element.id) { index, entity in
                QuickSwitcherRow(
                    result: QuickSwitcherResult(from: entity),
                    isHighlighted: index == selectedIndex
                )
                .id(index)
                .contentShape(Rectangle())
                .onTapGesture {
                    select(QuickSwitcherResult(from: entity))
                }
            }
        }

        SwitcherSectionHeader(title: "Sections")

        let sections: [(String, String, SidebarDestination)] = [
            ("Calendar", "calendar", .calendar),
            ("Clocks", "clock.fill", .clocks),
            ("Mechanics", "book.closed", .mechanics),
            ("Trait Groups", "square.stack.3d.up", .schema),
        ]

        ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
            let adjustedIndex = (recent.isEmpty ? 0 : recent.count) + index
            let result = QuickSwitcherResult(
                id: section.0,
                title: section.0,
                subtitle: nil,
                iconName: section.1,
                iconColor: .secondary,
                kind: .section(section.2)
            )
            QuickSwitcherRow(
                result: result,
                isHighlighted: adjustedIndex == selectedIndex
            )
            .id(adjustedIndex)
            .contentShape(Rectangle())
            .onTapGesture { select(result) }
        }
    }

    // MARK: - No Results

    private var noResultsView: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.title2)
                .foregroundStyle(.tertiary)
            Text("No results for \"\(query)\"")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    // MARK: - Search

    private var searchResults: [QuickSwitcherResult] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }

        var scored: [(result: QuickSwitcherResult, score: Int)] = []

        // Entities
        for entity in campaign.allEntityInstances {
            if let score = relevanceScore(query: q, name: entity.name, secondary: entity.instanceDescription) {
                scored.append((QuickSwitcherResult(from: entity), score))
            }
        }

        // Events
        for event in campaign.allEvents {
            if let score = relevanceScore(query: q, name: event.name, secondary: event.eventDescription) {
                scored.append((QuickSwitcherResult(from: event, campaign: campaign), score))
            }
        }

        // Clocks
        for clock in campaign.allClocks {
            if let score = relevanceScore(query: q, name: clock.name, secondary: clock.clockDescription) {
                scored.append((QuickSwitcherResult(from: clock), score))
            }
        }

        // Mechanics
        for mechanic in campaign.allMechanics {
            if let score = relevanceScore(query: q, name: mechanic.name, secondary: mechanic.procedureDescription) {
                scored.append((QuickSwitcherResult(from: mechanic), score))
            }
        }

        // Trait Groups
        for group in campaign.allTraitGroups {
            if let score = relevanceScore(query: q, name: group.name) {
                scored.append((QuickSwitcherResult(from: group), score))
            }
        }

        // Top-level sections
        let sections: [(String, String, SidebarDestination)] = [
            ("Calendar", "calendar", .calendar),
            ("Clocks", "clock.fill", .clocks),
            ("Mechanics", "book.closed", .mechanics),
            ("Trait Groups", "square.stack.3d.up", .schema),
        ]
        for section in sections {
            if let score = relevanceScore(query: q, name: section.0) {
                scored.append((QuickSwitcherResult(
                    id: section.0,
                    title: section.0,
                    subtitle: nil,
                    iconName: section.1,
                    iconColor: .secondary,
                    kind: .section(section.2)
                ), score))
            }
        }

        scored.sort { $0.score > $1.score }
        return Array(scored.prefix(20).map(\.result))
    }

    /// Returns a relevance score for a match, or nil if there's no match.
    /// Higher scores = better match. Exact name match ranks highest.
    private func relevanceScore(query q: String, name: String, secondary: String? = nil) -> Int? {
        let nameLower = name.lowercased()
        let qLower = q.lowercased()

        if nameLower == qLower { return 100 }                          // exact match
        if nameLower.hasPrefix(qLower) { return 75 }                   // prefix match
        if nameLower.localizedCaseInsensitiveContains(qLower) { return 50 } // substring in name
        if let sec = secondary, sec.localizedCaseInsensitiveContains(qLower) { return 25 } // match in description
        return nil
    }

    // MARK: - Selection

    private func moveSelection(by delta: Int) {
        let count = query.isEmpty
            ? min(campaign.allEntityInstances.count, 8) + 4
            : searchResults.count
        guard count > 0 else { return }
        selectedIndex = (selectedIndex + delta + count) % count
    }

    private func selectCurrent() {
        if query.isEmpty {
            let recentCount = min(campaign.allEntityInstances.count, 8)
            if selectedIndex < recentCount {
                let recent = campaign.allEntityInstances
                    .sorted { $0.modifiedAt > $1.modifiedAt }
                    .prefix(8)
                if let entity = Array(recent)[safe: selectedIndex] {
                    select(QuickSwitcherResult(from: entity))
                }
            } else {
                let sections: [SidebarDestination] = [.calendar, .clocks, .mechanics, .schema]
                let sectionIndex = selectedIndex - recentCount
                if let dest = sections[safe: sectionIndex] {
                    router.selectedDestination = dest
                    dismiss()
                }
            }
        } else {
            let results = searchResults
            guard let result = results[safe: selectedIndex] else { return }
            select(result)
        }
    }

    private func select(_ result: QuickSwitcherResult) {
        switch result.kind {
        case .entity(let entity):
            router.navigateToEntity(entity)
        case .event(let event):
            if let day = event.startDate {
                router.navigateToDay(day)
            }
        case .clock:
            router.navigateToClocks()
        case .mechanic(let mechanic):
            router.navigateToMechanic(mechanic)
        case .traitGroup(let group):
            router.navigateToTraitGroup(group)
        case .section(let dest):
            router.selectedDestination = dest
        }
        dismiss()
    }

    private func dismiss() {
        query = ""
        isPresented = false
    }
}

// MARK: - Quick Switcher Result

struct QuickSwitcherResult: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let iconName: String
    let iconColor: Color
    let kind: ResultKind

    enum ResultKind {
        case entity(EntityInstance)
        case event(CalendarEvent)
        case clock(Clock)
        case mechanic(ResolutionMechanic)
        case traitGroup(TraitGroup)
        case section(SidebarDestination)
    }

    init(id: String, title: String, subtitle: String?, iconName: String, iconColor: Color, kind: ResultKind) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconName = iconName
        self.iconColor = iconColor
        self.kind = kind
    }

    init(from entity: EntityInstance) {
        self.id = "entity-\(entity.id.uuidString)"
        self.title = entity.name
        self.subtitle = entity.entityType?.name
        self.iconName = entity.entityType?.iconName ?? "questionmark.folder"
        self.iconColor = Color(hex: entity.entityType?.colorHex ?? "#6B7280")
        self.kind = .entity(entity)
    }

    init(from event: CalendarEvent, campaign: Campaign) {
        self.id = "event-\(event.id.uuidString)"
        self.title = event.name
        let eventType = event.resolvedEventType(in: campaign)
        self.subtitle = eventType?.name ?? event.category.displayName
        self.iconName = eventType?.iconName ?? "calendar"
        self.iconColor = Color(hex: eventType?.colorHex ?? "#F59E0B")
        self.kind = .event(event)
    }

    init(from clock: Clock) {
        self.id = "clock-\(clock.id.uuidString)"
        self.title = clock.name
        self.subtitle = "\(clock.filledCount)/\(clock.totalSegments) segments"
        self.iconName = "clock.fill"
        self.iconColor = clock.isComplete ? .secondary : .accentColor
        self.kind = .clock(clock)
    }

    init(from mechanic: ResolutionMechanic) {
        self.id = "mechanic-\(mechanic.id.uuidString)"
        self.title = mechanic.name
        self.subtitle = mechanic.procedureDescription.isEmpty ? nil : String(mechanic.procedureDescription.prefix(60))
        self.iconName = "book.closed"
        self.iconColor = .purple
        self.kind = .mechanic(mechanic)
    }

    init(from group: TraitGroup) {
        self.id = "trait-\(group.id.uuidString)"
        self.title = group.name
        self.subtitle = "\(group.allProperties.count) properties"
        self.iconName = "square.stack.3d.up"
        self.iconColor = .indigo
        self.kind = .traitGroup(group)
    }
}

// MARK: - Quick Switcher Row

struct QuickSwitcherRow: View {
    let result: QuickSwitcherResult
    let isHighlighted: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Icon
            Image(systemName: result.iconName)
                .font(.body)
                .foregroundStyle(result.iconColor)
                .frame(width: 28, height: 28)
                .background(result.iconColor.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 6))

            // Text
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title)
                    .font(.body.weight(.medium))
                    .lineLimit(1)

                if let subtitle = result.subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Kind indicator
            Text(kindLabel)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(isHighlighted ? Color.accentColor.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
    }

    private var kindLabel: String {
        switch result.kind {
        case .entity: "Entity"
        case .event: "Event"
        case .clock: "Clock"
        case .mechanic: "Mechanic"
        case .traitGroup: "Trait Group"
        case .section: "Section"
        }
    }
}

// MARK: - Section Header

struct SwitcherSectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 4)
    }
}

// MARK: - Quick Switcher Button (for iOS / toolbar)

/// A floating button that opens the Quick Switcher on iOS.
struct QuickSwitcherButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.medium))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Color.accentColor)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.15), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }
}