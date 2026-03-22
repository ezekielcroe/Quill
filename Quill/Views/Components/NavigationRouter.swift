//
//  NavigationRouter.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Navigation Router

/// Centralized navigation state for the campaign workspace.
/// Drives both the three-column NavigationSplitView (regular width) and
/// single-column NavigationStack (compact width).
///
/// Extracted from ContentView so that QuickSwitcher, P2PStatusBar, and
/// cross-references can all navigate without knowing the current layout mode.
@Observable
final class NavigationRouter {

    // MARK: - Primary Navigation

    /// The currently selected sidebar destination.
    var selectedDestination: SidebarDestination? {
        didSet {
            if selectedDestination != oldValue {
                clearSecondarySelections()
                showingSearch = false
            }
        }
    }

    // MARK: - Secondary Selections (within a destination)

    /// Selected entity instance (shown in detail column for entity type destinations).
    var selectedEntityID: UUID?

    /// Selected calendar day (shown in detail column for calendar destination).
    var selectedDay: CalendarDate?

    /// Selected trait group (shown in detail column for schema destination).
    var selectedTraitGroupID: UUID?

    /// Selected mechanic (shown in detail column for mechanics destination).
    var selectedMechanicID: UUID?

    // MARK: - Search State

    var searchText: String = "" {
        didSet {
            if searchText != oldValue {
                showingSearch = !searchText.isEmpty
                if showingSearch { selectedDestination = nil }
                clearSearchSelections()
            }
        }
    }
    var showingSearch: Bool = false

    /// Search result selections (shown in detail column during search).
    var searchSelectedEntity: EntityInstance?
    var searchSelectedEvent: CalendarEvent?
    var searchSelectedMechanic: ResolutionMechanic?

    // MARK: - Sheet State

    var showingNewEntityType: Bool = false
    var editingEvent: CalendarEvent?
    var showingNewEventForDay: Bool = false

    // MARK: - Quick Switcher

    var showingQuickSwitcher: Bool = false

    // MARK: - Navigation Path (for compact/stack mode)

    /// Used by NavigationStack in compact layout for push navigation.
    var compactPath: [CompactDestination] = []

    // MARK: - Navigation Actions

    /// Navigate directly to an entity's detail view.
    /// Used by QuickSwitcher, cross-reference links, and search results.
    func navigateToEntity(_ entity: EntityInstance) {
        guard let typeID = entity.entityType?.id else { return }
        showingSearch = false
        searchText = ""
        selectedDestination = .entityType(typeID)
        // Small delay to let the content column load the entity list
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.selectedEntityID = entity.id
        }
    }

    /// Navigate to a specific calendar day.
    func navigateToDay(_ day: CalendarDate) {
        showingSearch = false
        searchText = ""
        selectedDestination = .calendar
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.selectedDay = day
        }
    }

    /// Navigate to a specific mechanic.
    func navigateToMechanic(_ mechanic: ResolutionMechanic) {
        showingSearch = false
        searchText = ""
        selectedDestination = .mechanics
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.selectedMechanicID = mechanic.id
        }
    }

    /// Navigate to a specific trait group.
    func navigateToTraitGroup(_ group: TraitGroup) {
        showingSearch = false
        searchText = ""
        selectedDestination = .schema
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            self.selectedTraitGroupID = group.id
        }
    }

    /// Navigate to a clock (via the clocks list).
    func navigateToClocks() {
        showingSearch = false
        searchText = ""
        selectedDestination = .clocks
    }

    // MARK: - Helpers

    private func clearSecondarySelections() {
        selectedEntityID = nil
        selectedDay = nil
        selectedTraitGroupID = nil
        selectedMechanicID = nil
        clearSearchSelections()
    }

    private func clearSearchSelections() {
        searchSelectedEntity = nil
        searchSelectedEvent = nil
        searchSelectedMechanic = nil
    }
}

// MARK: - Compact Navigation Destinations

/// Hashable destinations for NavigationStack push navigation in compact width.
enum CompactDestination: Hashable {
    case entityList(UUID)       // Entity type ID
    case entityDetail(UUID)     // Entity instance ID
    case calendar
    case calendarDay(CalendarDate)
    case clocks
    case mechanics
    case mechanicDetail(UUID)
    case schema
    case traitGroupDetail(UUID)
    case sharing
    case export
    case help
    case settings
}

// MARK: - CalendarDate Hashable conformance (needed for CompactDestination)

extension CalendarDate: Equatable {
    static func == (lhs: CalendarDate, rhs: CalendarDate) -> Bool {
        lhs.year == rhs.year && lhs.monthIndex == rhs.monthIndex && lhs.day == rhs.day
    }
}