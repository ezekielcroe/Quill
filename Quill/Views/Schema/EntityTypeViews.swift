import SwiftUI
import SwiftData

// MARK: - New Entity Type

struct NewEntityTypeView: View {
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var iconName = "folder"
    @State private var colorHex = "#6B7280"
    @State private var selectedTraitGroupIDs: Set<UUID> = []
    @State private var visibility: Visibility = .partyVisible

    private let iconOptions = [
        "folder", "person.fill", "person.2.fill", "building.2", "mappin",
        "shield.fill", "star.fill", "flag.fill", "crown.fill", "bolt.fill",
        "leaf.fill", "flame.fill", "drop.fill", "mountain.2.fill", "airplane",
        "book.fill", "scroll.fill", "wand.and.stars", "theatermasks.fill", "hammer.fill",
    ]

    private let colorOptions = [
        "#6B7280", "#EF4444", "#F97316", "#EAB308", "#22C55E",
        "#06B6D4", "#3B82F6", "#8B5CF6", "#EC4899", "#78716C",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Entity Type Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Appearance") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 10), spacing: 8) {
                        ForEach(iconOptions, id: \.self) { icon in
                            Button {
                                iconName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .frame(width: 36, height: 36)
                                    .background(iconName == icon ? Color.accentColor.opacity(0.2) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 10), spacing: 8) {
                        ForEach(colorOptions, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        if colorHex == hex {
                                            Circle()
                                                .strokeBorder(.primary, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section("Trait Groups") {
                    if campaign.allTraitGroups.isEmpty {
                        Text("No trait groups defined. Create trait groups in Campaign Settings first.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(campaign.allTraitGroups.sorted(by: { $0.sortOrder < $1.sortOrder })) { group in
                            Toggle(isOn: Binding(
                                get: { selectedTraitGroupIDs.contains(group.id) },
                                set: { isOn in
                                    if isOn {
                                        selectedTraitGroupIDs.insert(group.id)
                                    } else {
                                        selectedTraitGroupIDs.remove(group.id)
                                    }
                                }
                            )) {
                                VStack(alignment: .leading) {
                                    Text(group.name)
                                    Text("\(group.allProperties.count) properties")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section("Default Visibility") {
                    Picker("Visibility", selection: $visibility) {
                        ForEach(Visibility.allCases) { v in
                            Label(v.displayName, systemImage: v.iconName).tag(v)
                        }
                    }
                }
            }
            .navigationTitle("New Entity Type")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 450, minHeight: 400)
        #endif
    }

    private func create() {
        let entityType = EntityType(
            name: name.trimmingCharacters(in: .whitespaces),
            description: description,
            iconName: iconName,
            colorHex: colorHex
        )
        entityType.sortOrder = campaign.allEntityTypes.count
        entityType.defaultVisibility = visibility
        entityType.traitGroupIDs = Array(selectedTraitGroupIDs)
        entityType.campaign = campaign
        modelContext.insert(entityType)
        dismiss()
    }
}

// MARK: - Entity Type Editor

struct EntityTypeEditorView: View {
    @Bindable var entityType: EntityType
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewInlineProperty = false

    var body: some View {
        Form {
            detailsSection
            traitGroupsSection
            inlinePropertiesSection
            instancesSection
        }
        .navigationTitle("Edit \(entityType.name)")
        .sheet(isPresented: $showingNewInlineProperty) {
            NewPropertyDefinitionView(traitGroup: TraitGroup(name: ""), entityType: entityType, campaign: campaign)
        }
    }

    @ViewBuilder
    private var detailsSection: some View {
        Section("Details") {
            TextField("Name", text: $entityType.name)
            TextField("Description", text: $entityType.typeDescription, axis: .vertical)
                .lineLimit(2...6)
        }
    }

    @ViewBuilder
    private var traitGroupsSection: some View {
        Section("Attached Trait Groups") {
            ForEach(campaign.allTraitGroups.sorted(by: { $0.sortOrder < $1.sortOrder })) { group in
                Toggle(isOn: Binding(
                    get: { entityType.traitGroupIDs.contains(group.id) },
                    set: { isOn in
                        if isOn {
                            entityType.traitGroupIDs.append(group.id)
                        } else {
                            entityType.traitGroupIDs.removeAll { $0 == group.id }
                        }
                    }
                )) {
                    VStack(alignment: .leading) {
                        Text(group.name)
                        Text(group.sortedProperties.map(\.name).joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var inlinePropertiesSection: some View {
        Section("Inline Properties") {
            ForEach(entityType.sortedInlineProperties) { prop in
                NavigationLink {
                    PropertyDefinitionEditorView(property: prop, campaign: campaign)
                } label: {
                    PropertyDefinitionRow(property: prop)
                }
            }
            .onDelete(perform: deleteInlineProperties)

            Button {
                showingNewInlineProperty = true
            } label: {
                Label("Add Inline Property", systemImage: "plus")
            }
        }
    }

    @ViewBuilder
    private var instancesSection: some View {
        Section("Instances") {
            let instances = entityType.allInstances
            LabeledContent("Total", value: "\(instances.count)")
            LabeledContent("Active", value: "\(instances.filter { !$0.isRetired }.count)")
            LabeledContent("Retired", value: "\(instances.filter { $0.isRetired }.count)")
        }
    }

    private func deleteInlineProperties(at offsets: IndexSet) {
        let sorted = entityType.sortedInlineProperties
        for index in offsets {
            modelContext.delete(sorted[index])
        }
    }
}
