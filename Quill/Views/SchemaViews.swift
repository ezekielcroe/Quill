import SwiftUI
import SwiftData

// MARK: - Schema Overview

struct SchemaView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var showNewGroup = false
    @State private var showNewType = false

    var body: some View {
        List {
            Section("Trait Groups") {
                ForEach(groups, id: \.id) { group in
                    Button {
                        router.navigate(to: .traitGroup(id: group.id))
                    } label: {
                        HStack {
                            Text(group.name)
                            Spacer()
                            AudienceBadge(audience: group.defaultAudience)
                            Text("\(group.sortedProperties.count)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .archiveDeleteMenu(
                        recordName: group.name,
                        cascadeNote: "Deletes the group, its property definitions, and every value stored under them on every entity.",
                        isArchived: group.isArchived,
                        onArchive: { toggleArchive(group, "Trait Group") },
                        onDelete: { delete(group, "Delete Trait Group") }
                    )
                }
                Button("New Trait Group", systemImage: "plus") { showNewGroup = true }
            }

            Section("Entity Types") {
                ForEach(types, id: \.id) { type in
                    Button {
                        router.navigate(to: .entityType(id: type.id))
                    } label: {
                        HStack {
                            Label(type.name, systemImage: type.iconName)
                                .foregroundStyle(Color(hex: type.colorHex))
                            Spacer()
                            Text("\(type.allInstances.filter { !$0.isArchived }.count)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .archiveDeleteMenu(
                        recordName: type.name,
                        cascadeNote: "Deletes the type AND all \(type.allInstances.count) entities of this type, with their values, links, and images.",
                        isArchived: type.isArchived,
                        onArchive: { toggleArchive(type, "Entity Type") },
                        onDelete: { delete(type, "Delete Entity Type") }
                    )
                }
                Button("New Entity Type", systemImage: "plus") { showNewType = true }
            }

            Section("Event Types") {
                ForEach(eventTypes, id: \.id) { eventType in
                    EventTypeRow(eventType: eventType)
                }
            }
        }
        .navigationTitle("Schema")
        .sheet(isPresented: $showNewGroup) {
            NamePromptSheet(title: "New Trait Group") { name in
                modelContext.performUndoable("Create Trait Group") {
                    let group = TraitGroup(name: name, sortOrder: groups.count)
                    group.campaign = campaign
                    modelContext.insert(group)
                }
            }
        }
        .sheet(isPresented: $showNewType) {
            NamePromptSheet(title: "New Entity Type") { name in
                modelContext.performUndoable("Create Entity Type") {
                    let type = EntityType(name: name)
                    type.sortOrder = types.count
                    type.campaign = campaign
                    modelContext.insert(type)
                }
            }
        }
    }

    private var groups: [TraitGroup] {
        campaign.allTraitGroups.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var types: [EntityType] {
        campaign.allEntityTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var eventTypes: [EventType] {
        campaign.allEventTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func toggleArchive(_ record: any Archivable, _ label: String) {
        modelContext.performUndoable(record.isArchived ? "Unarchive \(label)" : "Archive \(label)") {
            record.isArchived.toggle()
        }
    }

    private func delete<T: PersistentModel>(_ record: T, _ actionName: String) {
        modelContext.performUndoable(actionName) {
            modelContext.delete(record)
        }
    }
}

struct EventTypeRow: View {
    @Bindable var eventType: EventType
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            Image(systemName: eventType.iconName)
                .foregroundStyle(Color(hex: eventType.colorHex))
            TextField("Name", text: $eventType.name)
        }
        .archiveDeleteMenu(
            recordName: eventType.name,
            cascadeNote: "Events of this type keep their data but lose the type label.",
            isArchived: eventType.isArchived,
            onArchive: {
                modelContext.performUndoable("Archive Event Type") { eventType.isArchived.toggle() }
            },
            onDelete: {
                modelContext.performUndoable("Delete Event Type") { modelContext.delete(eventType) }
            }
        )
    }
}

// MARK: - Trait Group Editor

struct TraitGroupEditorView: View {
    @Bindable var group: TraitGroup
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showNewProperty = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $group.name)
                TextField("Description", text: $group.groupDescription, axis: .vertical)
            }
            Section("Default Visibility") {
                AudiencePicker(audience: defaultAudienceBinding, players: campaign.allPlayers)
                Text("Per-entity overrides and per-property audiences can only narrow this, never widen it in a payload.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Properties") {
                ForEach(group.sortedProperties, id: \.id) { def in
                    NavigationLink {
                        PropertyDefinitionEditorView(definition: def, campaign: campaign)
                    } label: {
                        HStack {
                            Image(systemName: def.propertyType.iconName)
                            Text(def.name)
                            Spacer()
                            if def.audience.kind != .party {
                                AudienceBadge(audience: def.audience)
                            }
                            Text(def.propertyType.displayName)
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { source, destination in
                    modelContext.performUndoable("Reorder Properties") {
                        var ordered = group.sortedProperties
                        ordered.move(fromOffsets: source, toOffset: destination)
                        for (index, def) in ordered.enumerated() { def.sortOrder = index }
                    }
                }
                Button("New Property", systemImage: "plus") { showNewProperty = true }
            }
            Section("Used By") {
                let types = (group.entityTypeLinks ?? []).compactMap(\.entityType)
                if types.isEmpty {
                    Text("Not attached to any entity type yet.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(types, id: \.id) { type in
                    Label(type.name, systemImage: type.iconName)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(group.name)
        .sheet(isPresented: $showNewProperty) {
            NewPropertySheet(campaign: campaign) { name, type in
                modelContext.performUndoable("Create Property") {
                    let def = PropertyDefinition(name: name, type: type,
                                                 sortOrder: group.sortedProperties.count)
                    def.traitGroup = group
                    modelContext.insert(def)
                }
            }
        }
    }

    private var defaultAudienceBinding: Binding<Audience> {
        Binding(get: { group.defaultAudience },
                set: { new in
                    modelContext.performUndoable("Change Visibility") { group.defaultAudience = new }
                })
    }
}

// MARK: - Property Definition Editor

struct PropertyDefinitionEditorView: View {
    @Bindable var definition: PropertyDefinition
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var displayFormula = ""
    @State private var formulaError: String?
    @State private var enumOptionsText = ""

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $definition.name)
                TextField("Description", text: $definition.propertyDescription, axis: .vertical)
                Picker("Type", selection: $definition.propertyType) {
                    ForEach(PropertyType.allCases) {
                        Label($0.displayName, systemImage: $0.iconName).tag($0)
                    }
                }
            }
            Section("Visibility") {
                AudiencePicker(audience: audienceBinding, players: campaign.allPlayers)
            }
            typeConfiguration
        }
        .formStyle(.grouped)
        .navigationTitle(definition.name)
        .onAppear {
            displayFormula = FormulaEvaluator.translateToDisplay(
                storageFormula: definition.formula ?? "",
                definitions: siblingDefinitions
            )
            enumOptionsText = (definition.enumOptions ?? []).joined(separator: ", ")
        }
    }

    @ViewBuilder
    private var typeConfiguration: some View {
        switch definition.propertyType {
        case .number:
            Section("Number") {
                Toggle("Decimal", isOn: $definition.isDecimal)
                TextField("Soft minimum", value: $definition.softMin, format: .number)
                TextField("Soft maximum", value: $definition.softMax, format: .number)
            }
        case .enumeration:
            Section("Options") {
                TextField("Comma-separated", text: $enumOptionsText, axis: .vertical)
                    .onSubmit { commitEnumOptions() }
                Button("Save Options") { commitEnumOptions() }
            }
        case .track:
            Section("Track") {
                Stepper("Segments: \(definition.trackSegments ?? 4)",
                        value: Binding(get: { definition.trackSegments ?? 4 },
                                       set: { definition.trackSegments = $0 }),
                        in: 2...20)
            }
        case .reference, .multiReference:
            Section("Reference") {
                Picker("Allowed type", selection: allowedTypeBinding) {
                    Text("Any").tag(Optional<UUID>.none)
                    ForEach(campaign.allEntityTypes.filter { !$0.isArchived }, id: \.id) {
                        Text($0.name).tag(Optional($0.id))
                    }
                }
            }
        case .computed:
            Section("Formula") {
                TextField("floor(({Strength} - 10) / 2)", text: $displayFormula, axis: .vertical)
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                if let formulaError {
                    Text(formulaError).font(.caption).foregroundStyle(.red)
                }
                Button("Save Formula") { commitFormula() }
                Text("Reference properties by {Name}. Stored by ID, so later renames don't break the formula. Functions: floor, ceil, round, abs, min, max.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        default:
            EmptyView()
        }
    }

    private var siblingDefinitions: [PropertyDefinition] {
        definition.traitGroup?.allProperties
            ?? definition.entityType?.allPropertyDefinitions
            ?? []
    }

    private var audienceBinding: Binding<Audience> {
        Binding(get: { definition.audience },
                set: { new in
                    modelContext.performUndoable("Change Visibility") { definition.audience = new }
                })
    }

    private var allowedTypeBinding: Binding<UUID?> {
        Binding(get: { definition.allowedEntityType?.id },
                set: { newID in
                    definition.allowedEntityType = campaign.allEntityTypes.first { $0.id == newID }
                })
    }

    private func commitFormula() {
        switch FormulaEvaluator.translateToStorage(displayFormula: displayFormula,
                                                   definitions: siblingDefinitions) {
        case .success(let storage):
            modelContext.performUndoable("Edit Formula") { definition.formula = storage }
            formulaError = nil
        case .failure(let error):
            formulaError = error.localizedDescription
        }
    }

    private func commitEnumOptions() {
        let options = enumOptionsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        modelContext.performUndoable("Edit Options") { definition.enumOptions = options }
    }
}

// MARK: - Entity Type Editor

struct EntityTypeEditorView: View {
    @Bindable var entityType: EntityType
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showNewInline = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $entityType.name)
                TextField("Description", text: $entityType.typeDescription, axis: .vertical)
                TextField("SF Symbol", text: $entityType.iconName)
                Section("Default Visibility") {
                    AudiencePicker(audience: defaultAudienceBinding, players: campaign.allPlayers)
                    Text("GM-only types hide every instance from all payloads.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Trait Groups (ordered)") {
                ForEach(entityType.orderedTraitGroups, id: \.id) { group in
                    HStack {
                        Text(group.name)
                        Spacer()
                        Button("Detach", systemImage: "minus.circle") {
                            modelContext.performUndoable("Detach Trait Group") {
                                entityType.detach(group)
                            }
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                .onMove { source, destination in
                    modelContext.performUndoable("Reorder Trait Groups") {
                        var links = (entityType.traitLinks ?? []).sorted { $0.sortOrder < $1.sortOrder }
                        links.move(fromOffsets: source, toOffset: destination)
                        for (index, link) in links.enumerated() { link.sortOrder = index }
                    }
                }
                Menu("Attach Trait Group") {
                    ForEach(attachable, id: \.id) { group in
                        Button(group.name) {
                            modelContext.performUndoable("Attach Trait Group") {
                                entityType.attach(group)
                            }
                        }
                    }
                }
                .disabled(attachable.isEmpty)
            }
            Section("Inline Properties") {
                ForEach(entityType.sortedInlineProperties, id: \.id) { def in
                    NavigationLink {
                        PropertyDefinitionEditorView(definition: def, campaign: campaign)
                    } label: {
                        Label(def.name, systemImage: def.propertyType.iconName)
                    }
                }
                Button("New Inline Property", systemImage: "plus") { showNewInline = true }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(entityType.name)
        .sheet(isPresented: $showNewInline) {
            NewPropertySheet(campaign: campaign) { name, type in
                modelContext.performUndoable("Create Property") {
                    let def = PropertyDefinition(name: name, type: type,
                                                 sortOrder: entityType.sortedInlineProperties.count)
                    def.entityType = entityType
                    modelContext.insert(def)
                }
            }
        }
    }

    private var defaultAudienceBinding: Binding<Audience> {
        Binding(get: { entityType.defaultAudience },
                set: { new in
                    modelContext.performUndoable("Change Visibility") { entityType.defaultAudience = new }
                })
    }

    private var attachable: [TraitGroup] {
        let attachedIDs = Set(entityType.orderedTraitGroups.map(\.id))
        return campaign.allTraitGroups
            .filter { !$0.isArchived && !attachedIDs.contains($0.id) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }
}

// MARK: - Small prompts

struct NamePromptSheet: View {
    let title: String
    let onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form { TextField("Name", text: $name) }
                .formStyle(.grouped)
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Create") {
                            onCreate(name.trimmingCharacters(in: .whitespaces))
                            dismiss()
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 340, minHeight: 160)
        #endif
    }
}

struct NewPropertySheet: View {
    let campaign: Campaign
    let onCreate: (String, PropertyType) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var type = PropertyType.text

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Type", selection: $type) {
                    ForEach(PropertyType.allCases) {
                        Label($0.displayName, systemImage: $0.iconName).tag($0)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Property")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        onCreate(name.trimmingCharacters(in: .whitespaces), type)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 340, minHeight: 200)
        #endif
    }
}

// MARK: - Mechanics

struct MechanicsView: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showNew = false

    var body: some View {
        List {
            ForEach(mechanics, id: \.id) { mechanic in
                MechanicCard(mechanic: mechanic, campaign: campaign)
            }
        }
        .navigationTitle("Mechanics")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New Mechanic", systemImage: "plus") { showNew = true }
            }
        }
        .sheet(isPresented: $showNew) {
            NamePromptSheet(title: "New Mechanic") { name in
                modelContext.performUndoable("Create Mechanic") {
                    let mechanic = ResolutionMechanic(name: name)
                    mechanic.sortOrder = mechanics.count
                    mechanic.campaign = campaign
                    modelContext.insert(mechanic)
                }
            }
        }
        .overlay {
            if mechanics.isEmpty {
                EmptyHint(icon: "dice", title: "No mechanics",
                          message: "Reference cards for how rolls resolve at your table.")
            }
        }
    }

    private var mechanics: [ResolutionMechanic] {
        campaign.allMechanics.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }
}

struct MechanicCard: View {
    @Bindable var mechanic: ResolutionMechanic
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Name", text: $mechanic.name).font(.headline)
                Spacer()
                Menu {
                    Button("GM Only") { setAudience(.gmOnly) }
                    Button("Party") { setAudience(.party) }
                } label: {
                    AudienceBadge(audience: mechanic.audience)
                }
            }
            TextField("Procedure", text: $mechanic.procedureDescription, axis: .vertical)
            TextField("Notes", text: $mechanic.notes, axis: .vertical)
                .font(.caption)
        }
        .padding(.vertical, 4)
        .archiveDeleteMenu(
            recordName: mechanic.name,
            cascadeNote: nil,
            isArchived: mechanic.isArchived,
            onArchive: {
                modelContext.performUndoable("Archive Mechanic") { mechanic.isArchived.toggle() }
            },
            onDelete: {
                modelContext.performUndoable("Delete Mechanic") { modelContext.delete(mechanic) }
            }
        )
    }

    private func setAudience(_ audience: Audience) {
        modelContext.performUndoable("Change Visibility") { mechanic.audience = audience }
    }
}
