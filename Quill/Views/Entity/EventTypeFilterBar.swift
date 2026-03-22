//
//  EventTypeFilterBar.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI

// MARK: - Event Type Filter Bar (Phase 2.2)

struct EventTypeFilterBar: View {
    let eventTypes: [EventType]
    @Binding var selectedTypeID: UUID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // "All" capsule
                FilterCapsule(
                    label: "All",
                    icon: "line.3.horizontal.decrease",
                    color: .secondary,
                    isSelected: selectedTypeID == nil,
                    onTap: { selectedTypeID = nil }
                )

                // One capsule per event type
                ForEach(eventTypes) { eventType in
                    FilterCapsule(
                        label: eventType.name,
                        icon: eventType.iconName,
                        color: Color(hex: eventType.colorHex),
                        isSelected: selectedTypeID == eventType.id,
                        onTap: {
                            if selectedTypeID == eventType.id {
                                // Tapping the active filter deselects (shows all)
                                selectedTypeID = nil
                            } else {
                                selectedTypeID = eventType.id
                            }
                        }
                    )
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Filter Capsule

struct FilterCapsule: View {
    let label: String
    let icon: String
    let color: Color
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2)
                Text(label)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .foregroundStyle(isSelected ? .white : color)
            .background(
                isSelected
                    ? color
                    : color.opacity(0.1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Integration Guide
//
// In CalendarView.swift, replace the old monthEventsList filter:
//
//   OLD (dropdown Picker):
//     Picker("Filter", selection: $filterEventTypeID) {
//         Text("All").tag(UUID?.none)
//         ForEach(campaign.sortedEventTypes) { et in
//             Label(et.name, systemImage: et.iconName).tag(UUID?.some(et.id))
//         }
//     }
//     .frame(maxWidth: 200)
//
//   NEW (visual filter bar):
//     EventTypeFilterBar(
//         eventTypes: campaign.sortedEventTypes,
//         selectedTypeID: $filterEventTypeID
//     )
//
// Also move "Event Types" from the gear menu to a visible toolbar button:
//
//   OLD (hidden in gear menu):
//     ToolbarItem(placement: .secondaryAction) {
//         Menu {
//             Button { showingCalendarSetup = true } label: { ... }
//             Button { showingEventTypeManager = true } label: { ... }
//         } label: { ... }
//     }
//
//   NEW (visible in toolbar alongside Today and +):
//     ToolbarItem(placement: .secondaryAction) {
//         Button { showingEventTypeManager = true } label: {
//             Label("Event Types", systemImage: "tag")
//         }
//     }
//     ToolbarItem(placement: .secondaryAction) {
//         Button { showingCalendarSetup = true } label: {
//             Label("Calendar Settings", systemImage: "gearshape")
//         }
//     }
