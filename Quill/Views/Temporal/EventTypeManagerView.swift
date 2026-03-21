//
//  EventTypeManagerView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 21/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Event Type Manager

/// Displayed as a sheet from Calendar settings. Lets the GM manage event types.
struct EventTypeManagerView: View {
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var showingNewType = false
    @State private var isEditing = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(campaign.sortedEventTypes) { eventType in
                    HStack {
                        if isEditing {
                            Button(role: .destructive) {
                                withAnimation {
                                    modelContext.delete(eventType)
                                }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                        EventTypeRow(eventType: eventType)
                    }
                }
                .onMove(perform: moveTypes)

                if !isEditing {
                    Button {
                        showingNewType = true
                    } label: {
                        Label("New Event Type", systemImage: "plus")
                            .foregroundStyle(.accent)
                    }
                }
            }
            .navigationTitle("Event Types")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(isEditing ? "Done Editing" : "Edit") {
                        withAnimation {
                            isEditing.toggle()
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingNewType) {
                NewEventTypeView(campaign: campaign)
            }
            .overlay {
                if campaign.allEventTypes.isEmpty {
                    QuillEmptyState(
                        icon: "tag",
                        title: "No Event Types",
                        message: "Create event types to categorize your calendar events.",
                        buttonTitle: "Add Defaults",
                        action: { seedDefaults() }
                    )
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 350)
        #endif
    }

    private func deleteTypes(at offsets: IndexSet) {
        let sorted = campaign.sortedEventTypes
        for index in offsets {
            modelContext.delete(sorted[index])
        }
    }

    private func moveTypes(from source: IndexSet, to destination: Int) {
        var sorted = campaign.sortedEventTypes
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, type) in sorted.enumerated() {
            type.sortOrder = index
        }
    }

    private func seedDefaults() {
        for preset in EventType.defaultPresets() {
            preset.campaign = campaign
            modelContext.insert(preset)
        }
    }
}

// MARK: - Event Type Row

struct EventTypeRow: View {
    @Bindable var eventType: EventType

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: eventType.iconName)
                .foregroundStyle(Color(hex: eventType.colorHex))
                .frame(width: 24)
            TextField("Name", text: $eventType.name)
                .font(.body.weight(.medium))
            Spacer()
            Circle()
                .fill(Color(hex: eventType.colorHex))
                .frame(width: 12, height: 12)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - New Event Type

struct NewEventTypeView: View {
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var iconName = "calendar"
    @State private var colorHex = "#F59E0B"

    private let iconOptions = [
        "calendar", "book.pages", "note.text", "burst.fill",
        "person.2.fill", "magnifyingglass", "moon.fill",
        "globe.americas", "flag.fill", "star.fill",
        "heart.fill", "bolt.fill", "shield.fill",
        "map.fill", "leaf.fill", "crown.fill",
    ]

    private let colorOptions = [
        "#F59E0B", "#3B82F6", "#EF4444", "#8B5CF6",
        "#10B981", "#6B7280", "#F97316", "#EC4899",
        "#14B8A6", "#84CC16",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Event Type Name", text: $name)
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(iconOptions, id: \.self) { icon in
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.body)
                                    .frame(width: 36, height: 36)
                                    .background(
                                        iconName == icon
                                            ? Color.accentColor.opacity(0.15)
                                            : Color.clear
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(
                                                iconName == icon ? Color.accentColor : Color.clear,
                                                lineWidth: 1.5
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Color(hex: colorHex))
                        }
                    }
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                        ForEach(colorOptions, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 32, height: 32)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(.white, lineWidth: colorHex == hex ? 3 : 0)
                                    )
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color(hex: hex).opacity(0.5), lineWidth: colorHex == hex ? 1 : 0)
                                            .padding(-1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("Preview") {
                    HStack(spacing: 10) {
                        Image(systemName: iconName)
                            .foregroundStyle(Color(hex: colorHex))
                            .frame(width: 24)
                        Text(name.isEmpty ? "Event Type" : name)
                            .font(.body.weight(.medium))
                        Spacer()
                        Circle()
                            .fill(Color(hex: colorHex))
                            .frame(width: 10, height: 10)
                    }
                }
            }
            .navigationTitle("New Event Type")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
    }

    private func create() {
        let eventType = EventType(
            name: name.trimmingCharacters(in: .whitespaces),
            iconName: iconName,
            colorHex: colorHex,
            sortOrder: campaign.allEventTypes.count
        )
        eventType.campaign = campaign
        modelContext.insert(eventType)
        dismiss()
    }
}

// MARK: - Event Type Badge

/// Compact colored icon badge for event types, used in event rows.
struct EventTypeBadge: View {
    let eventType: EventType?
    let size: CGFloat

    init(_ eventType: EventType?, size: CGFloat = 8) {
        self.eventType = eventType
        self.size = size
    }

    var body: some View {
        if let eventType {
            Circle()
                .fill(Color(hex: eventType.colorHex))
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(Color.gray)
                .frame(width: size, height: size)
        }
    }
}
