//
//  EntityPickerSheet.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Entity Picker Sheet

/// A searchable, type-grouped entity picker presented as a sheet.
/// Replaces the flat toggle list in EventEditorView's entity references section.
/// Entities are grouped by entity type with colored headers and a search bar.
struct EntityPickerSheet: View {
    let campaign: Campaign
    @Binding var selectedEntityIDs: Set<UUID>
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Selected entities as removable chips
                if !selectedEntityIDs.isEmpty {
                    selectedChips
                    Divider()
                }

                // Grouped entity list
                List {
                    ForEach(filteredGroups, id: \.type.id) { group in
                        Section {
                            ForEach(group.entities) { entity in
                                EntityPickerRow(
                                    entity: entity,
                                    isSelected: selectedEntityIDs.contains(entity.id),
                                    onToggle: { toggleEntity(entity.id) }
                                )
                            }
                        } header: {
                            HStack(spacing: 8) {
                                Image(systemName: group.type.iconName)
                                    .foregroundStyle(Color(hex: group.type.colorHex))
                                    .font(.caption)
                                Text(group.type.name)
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                Text("\(group.selectedCount) selected")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    if filteredGroups.isEmpty && !searchText.isEmpty {
                        ContentUnavailableView.search(text: searchText)
                    }

                    if campaign.allEntityInstances.isEmpty {
                        Section {
                            Text("No entities in this campaign yet.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                #if os(macOS)
                .listStyle(.sidebar)
                #else
                .listStyle(.insetGrouped)
                #endif
            }
            .searchable(text: $searchText, prompt: "Filter entities...")
            .navigationTitle("Link Entities")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .cancellationAction) {
                    if !selectedEntityIDs.isEmpty {
                        Button("Clear All") {
                            selectedEntityIDs.removeAll()
                        }
                        .foregroundStyle(.red)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 450)
        #endif
    }

    // MARK: - Selected Chips

    @ViewBuilder
    private var selectedChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selectedEntities) { entity in
                    HStack(spacing: 6) {
                        if let type = entity.entityType {
                            Image(systemName: type.iconName)
                                .font(.caption2)
                                .foregroundStyle(Color(hex: type.colorHex))
                        }
                        Text(entity.name)
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Button {
                            selectedEntityIDs.remove(entity.id)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.fill.tertiary)
                    .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    // MARK: - Data

    private struct EntityGroup {
        let type: EntityType
        let entities: [EntityInstance]
        let selectedCount: Int
    }

    private var selectedEntities: [EntityInstance] {
        campaign.allEntityInstances
            .filter { selectedEntityIDs.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredGroups: [EntityGroup] {
        let sortedTypes = campaign.allEntityTypes.sorted { $0.sortOrder < $1.sortOrder }

        return sortedTypes.compactMap { type in
            var entities = type.allInstances
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

            if !searchText.isEmpty {
                entities = entities.filter {
                    $0.name.localizedCaseInsensitiveContains(searchText)
                }
            }

            guard !entities.isEmpty else { return nil }

            let selectedCount = entities.filter { selectedEntityIDs.contains($0.id) }.count

            return EntityGroup(type: type, entities: entities, selectedCount: selectedCount)
        }
    }

    private func toggleEntity(_ id: UUID) {
        if selectedEntityIDs.contains(id) {
            selectedEntityIDs.remove(id)
        } else {
            selectedEntityIDs.insert(id)
        }
    }
}

// MARK: - Entity Picker Row

struct EntityPickerRow: View {
    let entity: EntityInstance
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 12) {
                // Entity info
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(entity.name)
                            .font(.body)
                            .foregroundStyle(entity.isRetired ? .secondary : .primary)
                        if entity.isRetired {
                            RetiredBadge()
                        }
                    }
                    if !entity.instanceDescription.isEmpty {
                        Text(entity.instanceDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                // Selection indicator
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? .accent : .secondary.opacity(0.5))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
