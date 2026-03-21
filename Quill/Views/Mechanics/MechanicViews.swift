import SwiftUI
import SwiftData

// MARK: - Mechanic List (Selection-based)

struct MechanicListView: View {
    @Bindable var campaign: Campaign
    @Binding var selectedMechanicID: UUID?
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewMechanic = false
    @State private var editingMechanic: ResolutionMechanic?

    var body: some View {
        List(selection: $selectedMechanicID) {
            ForEach(sortedMechanics) { mechanic in
                MechanicRow(mechanic: mechanic, campaign: campaign)
                    .tag(mechanic.id)
            }
            .onDelete(perform: deleteMechanics)
            .onMove(perform: moveMechanics)
        }
        .listStyle(.sidebar)
        .navigationTitle("Mechanics")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingNewMechanic = true } label: {
                    Label("New Mechanic", systemImage: "plus")
                }
            }
        }
        .overlay {
            if campaign.allMechanics.isEmpty {
                QuillEmptyState(
                    icon: "book.closed",
                    title: "No Mechanics",
                    message: "Resolution mechanics are reference cards for how your system resolves actions.",
                    buttonTitle: "New Mechanic",
                    action: { showingNewMechanic = true }
                )
            }
        }
        .sheet(isPresented: $showingNewMechanic) {
            MechanicEditorView(campaign: campaign, mechanic: nil)
        }
        // Double-click or context menu to edit
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let mech = campaign.allMechanics.first(where: { $0.id == id }) {
                Button { editingMechanic = mech } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button(role: .destructive) { modelContext.delete(mech) } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .sheet(item: $editingMechanic) { mech in
            MechanicEditorView(campaign: campaign, mechanic: mech)
        }
    }

    private var sortedMechanics: [ResolutionMechanic] {
        campaign.allMechanics.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func deleteMechanics(at offsets: IndexSet) {
        let sorted = sortedMechanics
        for index in offsets { modelContext.delete(sorted[index]) }
    }

    private func moveMechanics(from source: IndexSet, to destination: Int) {
        var sorted = sortedMechanics
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, mech) in sorted.enumerated() { mech.sortOrder = index }
    }
}

// MARK: - Mechanic Row

struct MechanicRow: View {
    let mechanic: ResolutionMechanic
    let campaign: Campaign

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(mechanic.name).font(.body.weight(.medium))
            if !mechanic.procedureDescription.isEmpty {
                Text(mechanic.procedureDescription)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            let tagged = mechanic.taggedProperties(in: campaign)
            if !tagged.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "tag").font(.caption2)
                    Text(tagged.map(\.name).joined(separator: ", ")).lineLimit(1)
                }
                .font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Mechanic Editor (Sheet — Form is appropriate)

struct MechanicEditorView: View {
    @Bindable var campaign: Campaign
    let mechanic: ResolutionMechanic?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var procedure = ""
    @State private var notes = ""
    @State private var selectedPropertyIDs: Set<UUID> = []

    private var isEditing: Bool { mechanic != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Mechanic Name", text: $name) }
                Section("Procedure") {
                    TextField("Describe the resolution procedure...", text: $procedure, axis: .vertical).lineLimit(4...15)
                }
                Section("Notes") {
                    TextField("Outcomes, edge cases, tips...", text: $notes, axis: .vertical).lineLimit(2...8)
                }
                Section("Tagged Properties") {
                    Text("Select properties whose live values appear on the reference card during play.")
                        .font(.caption).foregroundStyle(.secondary)
                    let allProperties = allAvailableProperties
                    if allProperties.isEmpty {
                        Text("No properties defined yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(groupedProperties, id: \.groupName) { group in
                            DisclosureGroup(group.groupName) {
                                ForEach(group.properties) { prop in
                                    Toggle(isOn: Binding(
                                        get: { selectedPropertyIDs.contains(prop.id) },
                                        set: { if $0 { selectedPropertyIDs.insert(prop.id) } else { selectedPropertyIDs.remove(prop.id) } }
                                    )) {
                                        Label(prop.name, systemImage: prop.propertyType.iconName)
                                    }
                                }
                            }
                        }
                    }
                }
                if isEditing {
                    Section {
                        Button(role: .destructive) { if let mechanic { modelContext.delete(mechanic) }; dismiss() } label: {
                            Label("Delete Mechanic", systemImage: "trash").foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Edit Mechanic" : "New Mechanic")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Save" : "Create") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { loadExisting() }
        }
        #if os(macOS)
        .frame(minWidth: 500, minHeight: 500)
        #endif
    }

    private struct PropertyGroup { let groupName: String; let properties: [PropertyDefinition] }

    private var allAvailableProperties: [PropertyDefinition] {
        campaign.allTraitGroups.flatMap { $0.allProperties } + campaign.allEntityTypes.flatMap { $0.allInlineProperties }
    }

    private var groupedProperties: [PropertyGroup] {
        var groups: [PropertyGroup] = []
        for tg in campaign.allTraitGroups.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            if !tg.allProperties.isEmpty { groups.append(PropertyGroup(groupName: tg.name, properties: tg.sortedProperties)) }
        }
        for et in campaign.allEntityTypes.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            if !et.allInlineProperties.isEmpty { groups.append(PropertyGroup(groupName: "\(et.name) (inline)", properties: et.sortedInlineProperties)) }
        }
        return groups
    }

    private func loadExisting() {
        if let m = mechanic { name = m.name; procedure = m.procedureDescription; notes = m.notes; selectedPropertyIDs = Set(m.taggedPropertyIDs) }
    }

    private func save() {
        let target: ResolutionMechanic
        if let m = mechanic { target = m } else { target = ResolutionMechanic(name: name); target.campaign = campaign; target.sortOrder = campaign.allMechanics.count; modelContext.insert(target) }
        target.name = name.trimmingCharacters(in: .whitespaces); target.procedureDescription = procedure; target.notes = notes; target.taggedPropertyIDs = Array(selectedPropertyIDs)
        campaign.modifiedAt = Date(); dismiss()
    }
}

// MARK: - Live Reference Card (Inspector)

struct MechanicReferenceCard: View {
    let mechanic: ResolutionMechanic
    let campaign: Campaign
    let entity: EntityInstance?

    private func displayValue(for def: PropertyDefinition, entity: EntityInstance) -> String {
        if def.propertyType == .computed, let formula = def.formula {
            return ComputedPropertyEvaluator.displayString(
                formula: formula,
                entity: entity,
                campaign: campaign
            )
        }
        return entity.value(for: def)?.displayString ?? "—"
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(mechanic.name).font(.title2.weight(.bold))

                if !mechanic.procedureDescription.isEmpty {
                    SectionCard(title: "Procedure", icon: "text.alignleft") {
                        Text(mechanic.procedureDescription).font(.subheadline)
                    }
                }

                let tagged = mechanic.taggedProperties(in: campaign)
                if !tagged.isEmpty {
                    if let entity {
                        SectionCard(title: "Values for \(entity.name)", icon: "number") {
                            ForEach(tagged) { def in
                                HStack {
                                    Text(def.name).font(.subheadline).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(displayValue(for: def, entity: entity))
                                        .font(.subheadline.weight(.medium))
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    } else {
                        SectionCard(title: "Tagged Properties", icon: "tag") {
                            ForEach(tagged) { def in
                                HStack(spacing: 8) {
                                    Image(systemName: def.propertyType.iconName).font(.caption).foregroundStyle(.accent).frame(width: 18)
                                    Text(def.name).font(.subheadline)
                                    Spacer()
                                    Text(def.propertyType.displayName).font(.caption).foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }

                if !mechanic.notes.isEmpty {
                    SectionCard(title: "Notes", icon: "note.text") {
                        Text(mechanic.notes).font(.subheadline).foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 40)
            }
            .padding(24)
        }
        #if os(macOS)
        .background(Color(.windowBackgroundColor).opacity(0.5))
        #endif
    }
}
