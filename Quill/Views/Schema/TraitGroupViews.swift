import SwiftUI
import SwiftData

// MARK: - Trait Group List (Selection-based for three-column layout)

struct TraitGroupListView: View {
    @Bindable var campaign: Campaign
    @Binding var selectedTraitGroupID: UUID?
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewGroup = false

    var body: some View {
        List(selection: $selectedTraitGroupID) {
            Section {
                    HintBanner.traitGroups
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            ForEach(sortedGroups) { group in
                TraitGroupRow(group: group)
                    .tag(group.id)
            }
            .onDelete(perform: deleteGroups)
            .onMove(perform: moveGroups)
        }
        .listStyle(.sidebar)
        .navigationTitle("Trait Groups")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingNewGroup = true } label: {
                    Label("New Trait Group", systemImage: "plus")
                }
            }
        }
        .overlay {
            if campaign.allTraitGroups.isEmpty {
                QuillEmptyState(
                    icon: "square.stack.3d.up",
                    title: "No Trait Groups",
                    message: "Trait groups define the properties that entities can have. Create one to get started.",
                    buttonTitle: "New Trait Group",
                    action: { showingNewGroup = true }
                )
            }
        }
        .sheet(isPresented: $showingNewGroup) {
            NewTraitGroupView(campaign: campaign)
                .quillSheet()
        }
    }

    private var sortedGroups: [TraitGroup] {
        campaign.allTraitGroups.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func deleteGroups(at offsets: IndexSet) {
        let sorted = sortedGroups
        for index in offsets { modelContext.delete(sorted[index]) }
    }

    private func moveGroups(from source: IndexSet, to destination: Int) {
        var sorted = sortedGroups
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, group) in sorted.enumerated() { group.sortOrder = index }
    }
}

// MARK: - Trait Group Row

struct TraitGroupRow: View {
    let group: TraitGroup

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: group.defaultVisibility.iconName)
                .font(.caption)
                .foregroundStyle(visibilityColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 3) {
                Text(group.name)
                    .font(.body.weight(.medium))

                if !group.allProperties.isEmpty {
                    Text("\(group.allProperties.count) properties: \(group.sortedProperties.prefix(3).map(\.name).joined(separator: ", "))\(group.allProperties.count > 3 ? "…" : "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("No properties defined")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }

    private var visibilityColor: Color {
        switch group.defaultVisibility {
        case .private: .red
        case .gmOnly: .orange
        case .partyVisible: .green
        }
    }
}

// MARK: - Trait Group Detail View (with Property Reordering)

struct TraitGroupDetailView: View {
    @Bindable var traitGroup: TraitGroup
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewProperty = false
    @State private var editingProperty: PropertyDefinition?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Group Name", text: $traitGroup.name)
                                .font(.title2.weight(.bold))
                                .textFieldStyle(.plain)
                            VisibilityBadge(visibility: traitGroup.defaultVisibility)
                        }
                        Spacer()
                    }

                    TextField("Description...", text: $traitGroup.groupDescription, axis: .vertical)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textFieldStyle(.plain)
                        .lineLimit(1...4)
                }
                .padding(.horizontal, QuillTheme.pageInset)
                .padding(.top, 16)

                Divider().padding(.horizontal, QuillTheme.pageInset)

                // Visibility picker
                SectionCard(title: "Default Visibility", icon: "eye") {
                    Picker("Visibility", selection: Binding(
                        get: { traitGroup.defaultVisibility },
                        set: { traitGroup.defaultVisibility = $0 }
                    )) {
                        ForEach(Visibility.allCases) { v in
                            Label(v.displayName, systemImage: v.iconName).tag(v)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, QuillTheme.pageInset)

                // Properties — with drag reordering
                SectionCard(
                    title: "Properties (\(traitGroup.allProperties.count))",
                    icon: "list.bullet",
                    headerAccessory: {
                        Button { showingNewProperty = true } label: {
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(.accent)
                        }
                        .buttonStyle(.plain)
                    },
                    content: {
                        if traitGroup.allProperties.isEmpty {
                            Text("No properties yet. Add properties to define what data this group tracks.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            // Reorderable property list
                            ForEach(Array(traitGroup.sortedProperties.enumerated()), id: \.element.id) { index, prop in
                                VStack(alignment: .leading, spacing: 0) {
                                    HStack(spacing: 0) {
                                        // Drag handle
                                        Image(systemName: "line.3.horizontal")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .frame(width: 24)
                                            .padding(.trailing, 6)

                                        // Property card
                                        Button {
                                            editingProperty = prop
                                        } label: {
                                            PropertyDefinitionCard(property: prop)
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    if index < traitGroup.sortedProperties.count - 1 {
                                        Divider()
                                            .opacity(0.5)
                                            .padding(.leading, 30)
                                    }
                                }
                            }
                            .onMove(perform: moveProperties)
                            .onDelete { offsets in
                                let sorted = traitGroup.sortedProperties
                                for i in offsets { modelContext.delete(sorted[i]) }
                            }
                        }
                    }
                )
                .padding(.horizontal, QuillTheme.pageInset)

                // Usage — which entity types use this group
                let usingTypes = campaign.allEntityTypes.filter { $0.traitGroupIDs.contains(traitGroup.id) }
                SectionCard(title: "Used By (\(usingTypes.count))", icon: "link") {
                    if usingTypes.isEmpty {
                        Text("Not attached to any entity types yet")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(usingTypes) { type in
                            HStack(spacing: 8) {
                                EntityTypeBadge(type, size: 24)
                                Text(type.name).font(.subheadline)
                                Spacer()
                                Text("\(type.allInstances.count) instances")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                .padding(.horizontal, QuillTheme.pageInset)

                // Delete
                if !campaign.isReadOnly {
                    Button(role: .destructive) {
                        modelContext.delete(traitGroup)
                    } label: {
                        Label("Delete Trait Group", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .padding(.horizontal, QuillTheme.pageInset)
                }

                Spacer(minLength: 40)
            }
        }
        .background(QuillTheme.canvasBackground)
        .sheet(isPresented: $showingNewProperty) {
            NewPropertyDefinitionView(traitGroup: traitGroup, campaign: campaign)
                .quillSheet()
        }
        .sheet(item: $editingProperty) { prop in
            NavigationStack {
                PropertyDefinitionEditorView(property: prop, campaign: campaign)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { editingProperty = nil }
                        }
                    }
            }
            #if os(macOS)
            .frame(minWidth: 420, minHeight: 350)
            #endif
        }
    }

    // MARK: - Property Reordering

    private func moveProperties(from source: IndexSet, to destination: Int) {
        var sorted = traitGroup.sortedProperties
        sorted.move(fromOffsets: source, toOffset: destination)
        for (index, prop) in sorted.enumerated() {
            prop.sortOrder = index
        }
    }
}

// MARK: - Property Definition Card (for trait group detail)

struct PropertyDefinitionCard: View {
    let property: PropertyDefinition

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: property.propertyType.iconName)
                .foregroundStyle(.accent)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(property.name)
                    .font(.subheadline.weight(.medium))

                HStack(spacing: 6) {
                    Text(property.propertyType.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if property.isTag {
                        Text("Tag")
                            .font(.caption2)
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(.blue.opacity(0.1))
                            .foregroundStyle(.blue)
                            .clipShape(Capsule())
                    }
                    if let min = property.softMin, let max = property.softMax {
                        Text("\(Int(min))–\(Int(max))")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let segments = property.trackSegments {
                        Text("\(segments) seg")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let die = property.defaultDieType {
                        Text(die.rawValue)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let opts = property.enumOptions, !opts.isEmpty {
                        Text(opts.joined(separator: ", "))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if property.propertyType == .computed, let formula = property.formula {
                        Text("= \(formula)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer()

            // Visibility indicator
            Image(systemName: property.visibility.iconName)
                .font(.caption2)
                .foregroundStyle(property.visibility == .partyVisible ? .green : .orange)
        }
        .padding(.vertical, QuillTheme.propertyRowPaddingV)
    }
}

// MARK: - New Trait Group (Sheet — Form is appropriate)

struct NewTraitGroupView: View {
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var visibility: Visibility = .partyVisible

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }
                Section("Default Visibility") {
                    Picker("Visibility", selection: $visibility) {
                        ForEach(Visibility.allCases) { v in
                            Label(v.displayName, systemImage: v.iconName).tag(v)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("New Trait Group")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 200)
        #endif
    }

    private func create() {
        let group = TraitGroup(name: name.trimmingCharacters(in: .whitespaces), description: description, visibility: visibility, sortOrder: campaign.allTraitGroups.count)
        group.campaign = campaign
        modelContext.insert(group)
        dismiss()
    }
}

// MARK: - Property Definition Row (used by EntityTypeViews)

struct PropertyDefinitionRow: View {
    let property: PropertyDefinition
    var body: some View {
        HStack {
            Image(systemName: property.propertyType.iconName)
                .foregroundStyle(.accent)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(property.name).font(.body)
                HStack(spacing: 8) {
                    Text(property.propertyType.displayName)
                    if property.isTag { Text("• Tag") }
                    if let min = property.softMin, let max = property.softMax { Text("• \(Int(min))–\(Int(max))") }
                    if let segments = property.trackSegments { Text("• \(segments) segments") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - New Property Definition (Sheet — Form is appropriate)

struct NewPropertyDefinitionView: View {
    let traitGroup: TraitGroup
    var entityType: EntityType? = nil
    var campaign: Campaign? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var propertyType: PropertyType = .text
    @State private var visibility: Visibility = .partyVisible
    @State private var useSoftBounds = false
    @State private var softMin: Double = 0
    @State private var softMax: Double = 20
    @State private var isDecimal = false
    @State private var isTag = false
    @State private var enumOptionsText = ""
    @State private var trackSegments = 4
    @State private var defaultDieType: DieType = .d6
    @State private var defaultDieQuantity = 1
    @State private var constrainToEntityType = false
    @State private var allowedEntityTypeID: UUID?
    @State private var formulaText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Property Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical).lineLimit(2...4)
                }
                Section("Type") {
                    Picker("Property Type", selection: $propertyType) {
                        ForEach(PropertyType.allCases) { type in
                            Label(type.displayName, systemImage: type.iconName).tag(type)
                        }
                    }
                }
                typeSpecificSection
                Section("Visibility") {
                    Picker("Visibility", selection: $visibility) {
                        ForEach(Visibility.allCases) { v in
                            Label(v.displayName, systemImage: v.iconName).tag(v)
                        }
                    }
                }
            }
            .navigationTitle("New Property")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
        #endif
    }

    @ViewBuilder
    private var typeSpecificSection: some View {
        switch propertyType {
        case .number:
            Section("Number Options") {
                Toggle("Decimal values", isOn: $isDecimal)
                Toggle("Soft bounds", isOn: $useSoftBounds)
                if useSoftBounds {
                    HStack {
                        TextField("Min", value: $softMin, format: .number)
                        Text("to")
                        TextField("Max", value: $softMax, format: .number)
                    }
                }
            }
        case .text:
            Section("Text Options") {
                Toggle("Mechanical tag", isOn: $isTag)
                if isTag { Text("Tags indicate mechanical significance (Fate aspects, BitD abilities).").font(.caption).foregroundStyle(.secondary) }
            }
        case .enumeration:
            Section("Enum Options") {
                TextField("Options (comma-separated)", text: $enumOptionsText, axis: .vertical).lineLimit(2...4)
                Text("e.g. Controlled, Risky, Desperate").font(.caption).foregroundStyle(.secondary)
            }
        case .track:
            Section("Track Options") { Stepper("Segments: \(trackSegments)", value: $trackSegments, in: 1...20) }
        case .dieValue:
            Section("Die Options") {
                Picker("Default Die", selection: $defaultDieType) { ForEach(DieType.allCases) { die in Text(die.rawValue).tag(die) } }
                Stepper("Default Quantity: \(defaultDieQuantity)", value: $defaultDieQuantity, in: 1...10)
            }
        case .reference, .multiReference:
            Section(propertyType == .multiReference ? "Multi-Reference Options" : "Reference Options") {
                if let campaign, !campaign.allEntityTypes.isEmpty {
                    Toggle("Constrain to entity type", isOn: $constrainToEntityType)
                    if constrainToEntityType {
                        Picker("Allowed Type", selection: $allowedEntityTypeID) {
                            Text("Any").tag(UUID?.none)
                            ForEach(campaign.allEntityTypes.sorted(by: { $0.sortOrder < $1.sortOrder })) { type in
                                Label(type.name, systemImage: type.iconName).tag(UUID?.some(type.id))
                            }
                        }
                    }
                } else {
                    Text("Create entity types first to enable type constraints.").font(.caption).foregroundStyle(.secondary)
                }
            }
        case .boolean:
            EmptyView()
        case .computed:
            Section("Formula") {
                TextField("e.g. floor(({Strength} - 10) / 2)", text: $formulaText, axis: .vertical)
                    .lineLimit(2...4)
                    .font(.body.monospaced())
                Text("Reference other number properties using {Property Name}.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Functions: floor(), ceil(), round(), abs(), min(a,b), max(a,b)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func create() {
        let existingCount = traitGroup.allProperties.count + (entityType?.allInlineProperties.count ?? 0)
        let prop = PropertyDefinition(name: name.trimmingCharacters(in: .whitespaces), type: propertyType, description: description, sortOrder: existingCount, visibility: visibility)
        switch propertyType {
        case .number: prop.isDecimal = isDecimal; if useSoftBounds { prop.softMin = softMin; prop.softMax = softMax }
        case .text: prop.isTag = isTag
        case .enumeration: prop.enumOptions = enumOptionsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        case .track: prop.trackSegments = trackSegments
        case .dieValue: prop.defaultDieType = defaultDieType; prop.defaultDieQuantity = defaultDieQuantity
        case .reference, .multiReference: if constrainToEntityType { prop.allowedEntityTypeID = allowedEntityTypeID }
        case .boolean: break
        case .computed: prop.formula = formulaText.isEmpty ? nil : formulaText
        }
        if let entityType { prop.entityType = entityType } else { prop.traitGroup = traitGroup }
        modelContext.insert(prop)
        dismiss()
    }
}
