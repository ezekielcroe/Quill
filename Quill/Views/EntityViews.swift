import SwiftUI
import SwiftData

// MARK: - Entity List

struct EntityListView: View {
    let campaign: Campaign
    let entityType: EntityType?   // nil = all

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var searchText = ""
    @State private var showArchived = false
    @State private var showNewEntity = false

    var body: some View {
        List {
            ForEach(groupedTypes, id: \.id) { type in
                Section(type.name) {
                    ForEach(instances(of: type), id: \.id) { entity in
                        row(entity)
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search entities")
        .navigationTitle(entityType?.name ?? "Entities")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("New", systemImage: "plus") { showNewEntity = true }
                    .disabled(campaign.allEntityTypes.filter { !$0.isArchived }.isEmpty)
            }
            ToolbarItem {
                Toggle("Archived", systemImage: "archivebox", isOn: $showArchived)
            }
        }
        .sheet(isPresented: $showNewEntity) {
            NewEntitySheet(campaign: campaign, preselectedType: entityType) { entity in
                router.navigate(to: .entity(id: entity.id))
            }
        }
        .overlay {
            if groupedTypes.allSatisfy({ instances(of: $0).isEmpty }) {
                EmptyHint(icon: "person.text.rectangle", title: "No entities",
                          message: campaign.allEntityTypes.isEmpty
                            ? "Define an entity type under Schema first."
                            : "Create your first entity with the + button.")
            }
        }
    }

    private var groupedTypes: [EntityType] {
        let types = entityType.map { [$0] }
            ?? campaign.allEntityTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
        return types
    }

    private func instances(of type: EntityType) -> [EntityInstance] {
        type.allInstances
            .filter { showArchived || !$0.isArchived }
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
    }

    private func row(_ entity: EntityInstance) -> some View {
        Button {
            router.navigate(to: .entity(id: entity.id))
        } label: {
            HStack {
                Text(entity.name)
                    .strikethrough(entity.isRetired)
                if entity.isArchived {
                    Image(systemName: "archivebox").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .buttonStyle(.plain)
        .archiveDeleteMenu(
            recordName: entity.name,
            cascadeNote: "Deletes the entity and its property values. Links from events and threads are removed; references from other sheets clear to —.",
            isArchived: entity.isArchived,
            onArchive: {
                modelContext.performUndoable(entity.isArchived ? "Unarchive Entity" : "Archive Entity") {
                    entity.isArchived.toggle()
                }
            },
            onDelete: {
                modelContext.performUndoable("Delete Entity") {
                    modelContext.delete(entity)
                }
            }
        )
    }
}

// MARK: - New Entity

struct NewEntitySheet: View {
    let campaign: Campaign
    let preselectedType: EntityType?
    let onCreate: (EntityInstance) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selectedTypeID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Type", selection: $selectedTypeID) {
                    Text("Choose…").tag(Optional<UUID>.none)
                    ForEach(types, id: \.id) { Text($0.name).tag(Optional($0.id)) }
                }
            }
            .formStyle(.grouped)
            .onAppear { selectedTypeID = preselectedType?.id ?? types.first?.id }
            .navigationTitle("New Entity")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || selectedTypeID == nil)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 200)
        #endif
    }

    private var types: [EntityType] {
        campaign.allEntityTypes.filter { !$0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private func create() {
        guard let type = types.first(where: { $0.id == selectedTypeID }) else { return }
        let entity = modelContext.performUndoable("Create Entity") {
            let entity = EntityInstance(name: name.trimmingCharacters(in: .whitespaces),
                                        entityType: type, campaign: campaign)
            modelContext.insert(entity)
            return entity
        }
        dismiss()
        onCreate(entity)
    }
}

// MARK: - Entity Detail

struct EntityDetailView: View {
    @Bindable var entity: EntityInstance
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $entity.name)
                    .font(.title3.bold())
                    .onSubmit { entity.touch() }
                Toggle("Retired", isOn: Binding(
                    get: { entity.isRetired },
                    set: { newValue in
                        modelContext.performUndoable(newValue ? "Retire Entity" : "Unretire Entity") {
                            entity.isRetired = newValue
                            entity.touch()
                        }
                    }
                ))
            }

            Section("Description") {
                TextEditor(text: descriptionBinding)
                    .frame(minHeight: 60)
                if !entity.instanceDescription.isEmpty {
                    RichTextDisplay(source: entity.instanceDescription, campaign: campaign)
                        .font(.callout)
                }
            }

            ForEach(entity.entityType?.orderedTraitGroups ?? [], id: \.id) { group in
                traitGroupSection(group)
            }

            if !(entity.entityType?.sortedInlineProperties.isEmpty ?? true) {
                Section("Type Properties") {
                    ForEach(entity.entityType?.sortedInlineProperties ?? [], id: \.id) { def in
                        PropertyRow(definition: def, entity: entity, campaign: campaign)
                    }
                }
            }

            backlinksSection
        }
        .formStyle(.grouped)
        .navigationTitle(entity.name)
        .onDisappear {
            if modelContext.hasChanges { try? modelContext.save() }
        }
    }

    private var descriptionBinding: Binding<String> {
        Binding(
            get: { entity.instanceDescription },
            set: { newValue in
                entity.instanceDescription = newValue
                entity.touch()
            }
        )
    }

    // MARK: Trait group section with per-instance audience override

    private func traitGroupSection(_ group: TraitGroup) -> some View {
        Section {
            ForEach(group.sortedProperties, id: \.id) { def in
                PropertyRow(definition: def, entity: entity, campaign: campaign)
            }
        } header: {
            HStack {
                Text(group.name)
                Spacer()
                Menu {
                    audienceOverrideMenu(for: group)
                } label: {
                    AudienceBadge(audience: entity.effectiveAudience(for: group))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private func audienceOverrideMenu(for group: TraitGroup) -> some View {
        Button("Group default (\(group.defaultAudience.displayName))") {
            setOverride(nil, for: group)
        }
        Button("GM Only") { setOverride(.gmOnly, for: group) }
        Button("Party") { setOverride(.party, for: group) }
        if !campaign.allPlayers.filter({ !$0.isArchived }).isEmpty {
            Menu("Specific Players") {
                ForEach(campaign.allPlayers.filter { !$0.isArchived }, id: \.id) { player in
                    Button(player.name) {
                        var current = entity.effectiveAudience(for: group)
                        if current.kind != .players { current = .only([]) }
                        var ids = current.playerIDs
                        if ids.contains(player.id) { ids.remove(player.id) } else { ids.insert(player.id) }
                        setOverride(.only(ids), for: group)
                    }
                }
            }
        }
    }

    private func setOverride(_ audience: Audience?, for group: TraitGroup) {
        modelContext.performUndoable("Change Visibility") {
            var overrides = entity.audienceOverrides
            overrides[group.id] = audience
            entity.audienceOverrides = overrides
            entity.touch()
        }
    }

    // MARK: Backlinks

    @ViewBuilder
    private var backlinksSection: some View {
        let events = entity.linkedEvents.filter { !$0.isArchived }
        let threads = entity.linkedThreads.filter { !$0.isArchived }
        if !events.isEmpty || !threads.isEmpty {
            Section("Appears In") {
                ForEach(threads, id: \.id) { thread in
                    Button {
                        router.navigate(to: .thread(id: thread.id))
                    } label: {
                        Label(thread.name, systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    }
                    .buttonStyle(.plain)
                }
                ForEach(events.sorted { ($0.startEpochDay ?? .max) < ($1.startEpochDay ?? .max) }, id: \.id) { event in
                    Button {
                        router.navigate(to: .event(id: event.id))
                    } label: {
                        Label(event.name, systemImage: "calendar")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Property Row (one editor per type)

struct PropertyRow: View {
    let definition: PropertyDefinition
    @Bindable var entity: EntityInstance
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var showReferencePicker = false

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(definition.name)
                if definition.audience.kind != .party {
                    AudienceBadge(audience: definition.audience)
                }
            }
            Spacer()
            editor
        }
        .sheet(isPresented: $showReferencePicker) {
            ReferencePickerSheet(definition: definition, entity: entity, campaign: campaign)
        }
    }

    @ViewBuilder
    private var editor: some View {
        switch definition.propertyType {
        case .number:
            TextField("—", value: numberBinding, format: .number)
                .multilineTextAlignment(.trailing)
                #if os(iOS)
                .keyboardType(definition.isDecimal ? .decimalPad : .numberPad)
                #endif
                .frame(maxWidth: 100)

        case .text:
            TextField("—", text: textBinding)
                .multilineTextAlignment(.trailing)

        case .boolean:
            Toggle("", isOn: boolBinding).labelsHidden()

        case .dieValue:
            HStack(spacing: 4) {
                Stepper(value: dieQuantityBinding, in: 1...20) {
                    Text("\(value?.dieQuantity ?? 1)×").monospacedDigit()
                }
                .fixedSize()
                Picker("", selection: dieBinding) {
                    Text("—").tag(Optional<DieType>.none)
                    ForEach(DieType.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }
                .labelsHidden()
                .fixedSize()
            }

        case .enumeration:
            Picker("", selection: enumBinding) {
                Text("—").tag(Optional<String>.none)
                ForEach(definition.enumOptions ?? [], id: \.self) { Text($0).tag(Optional($0)) }
            }
            .labelsHidden()

        case .track:
            trackEditor

        case .reference:
            Button {
                showReferencePicker = true
            } label: {
                Text(value?.referencedEntity?.name ?? "Choose…")
                    .foregroundStyle(value?.referencedEntity == nil ? .secondary : .primary)
            }

        case .multiReference:
            Button {
                showReferencePicker = true
            } label: {
                let names = value?.referencedEntities.map(\.name) ?? []
                Text(names.isEmpty ? "Choose…" : names.joined(separator: ", "))
                    .foregroundStyle(names.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
            }

        case .computed:
            if let formula = definition.formula {
                Text(FormulaEvaluator.displayString(formula: formula, entity: entity))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text("—").foregroundStyle(.secondary)
            }
        }
    }

    private var trackEditor: some View {
        let total = definition.trackSegments ?? 4
        let filled = value?.trackFilledSegments ?? 0
        return HStack(spacing: 3) {
            ForEach(0..<total, id: \.self) { index in
                Button {
                    setTrack(index < filled ? index : index + 1)
                } label: {
                    Image(systemName: index < filled ? "square.fill" : "square")
                        .foregroundStyle(index < filled ? Color.accentColor : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Value plumbing

    private var value: PropertyValue? { entity.value(for: definition) }

    private func mutate(_ name: String, _ body: (PropertyValue) -> Void) {
        modelContext.performUndoable(name) {
            body(entity.getOrCreateValue(for: definition))
            entity.touch()
        }
    }

    private var numberBinding: Binding<Double?> {
        Binding(get: { value?.numberValue },
                set: { new in mutate("Edit \(definition.name)") { $0.numberValue = new } })
    }

    private var textBinding: Binding<String> {
        Binding(get: { value?.textValue ?? "" },
                set: { new in mutate("Edit \(definition.name)") { $0.textValue = new } })
    }

    private var boolBinding: Binding<Bool> {
        Binding(get: { value?.boolValue ?? false },
                set: { new in mutate("Toggle \(definition.name)") { $0.boolValue = new } })
    }

    private var dieBinding: Binding<DieType?> {
        Binding(get: { value?.dieType },
                set: { new in mutate("Edit \(definition.name)") { $0.dieType = new } })
    }

    private var dieQuantityBinding: Binding<Int> {
        Binding(get: { value?.dieQuantity ?? 1 },
                set: { new in mutate("Edit \(definition.name)") { $0.dieQuantity = new } })
    }

    private var enumBinding: Binding<String?> {
        Binding(get: { value?.enumValue },
                set: { new in mutate("Edit \(definition.name)") { $0.enumValue = new } })
    }

    private func setTrack(_ count: Int) {
        mutate("Edit \(definition.name)") { $0.trackFilledSegments = max(0, min(count, definition.trackSegments ?? count)) }
    }
}

// MARK: - Reference Picker

struct ReferencePickerSheet: View {
    let definition: PropertyDefinition
    @Bindable var entity: EntityInstance
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                if definition.propertyType == .reference {
                    Button("None") {
                        modelContext.performUndoable("Clear \(definition.name)") {
                            entity.getOrCreateValue(for: definition).referencedEntity = nil
                            entity.touch()
                        }
                        dismiss()
                    }
                }
                ForEach(candidates, id: \.id) { candidate in
                    Button {
                        select(candidate)
                    } label: {
                        HStack {
                            Text(candidate.name)
                            Spacer()
                            if isSelected(candidate) {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText)
            .navigationTitle(definition.name)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }

    private var candidates: [EntityInstance] {
        campaign.allEntityInstances
            .filter { !$0.isArchived && $0.id != entity.id }
            .filter { definition.allowedEntityType == nil || $0.entityType?.id == definition.allowedEntityType?.id }
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
    }

    private func isSelected(_ candidate: EntityInstance) -> Bool {
        let value = entity.value(for: definition)
        if definition.propertyType == .reference {
            return value?.referencedEntity?.id == candidate.id
        }
        return value?.referencedEntities.contains { $0.id == candidate.id } ?? false
    }

    private func select(_ candidate: EntityInstance) {
        modelContext.performUndoable("Edit \(definition.name)") {
            let value = entity.getOrCreateValue(for: definition)
            if definition.propertyType == .reference {
                value.referencedEntity = candidate
                entity.touch()
                dismiss()
            } else {
                if isSelected(candidate) {
                    value.removeReference(to: candidate)
                } else {
                    value.addReference(candidate)
                }
                entity.touch()
            }
        }
    }
}
