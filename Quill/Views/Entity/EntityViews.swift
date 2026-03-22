import SwiftUI
import SwiftData

// MARK: - Entity List View

struct EntityListView: View {
    @Bindable var campaign: Campaign
    @Bindable var entityType: EntityType
    @Binding var selectedEntityID: UUID?
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewEntity = false
    @State private var showingTypeEditor = false
    @State private var showRetired = false
    @State private var entityToDelete: EntityInstance?
    @State private var newEntityName = ""

    var body: some View {
        List(selection: $selectedEntityID) {
            // Inline quick-create
            if !campaign.isReadOnly {
                Section {
                    QuickCreateField(
                        placeholder: "New \(entityType.name)..."
                    ) { name in
                        let instance = EntityInstance(
                            name: name,
                            entityType: entityType,
                            campaign: campaign
                        )
                        modelContext.insert(instance)
                        campaign.modifiedAt = Date()
                        // Select the new entity to show in detail
                        selectedEntityID = instance.id
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                    .listRowSeparator(.hidden)
                }
            }

            // Active entities
            if !activeInstances.isEmpty {
                Section(activeInstances.count == 1 ? "1 Active" : "\(activeInstances.count) Active") {
                    ForEach(activeInstances) { instance in
                        EntityCardRow(entity: instance, campaign: campaign)
                            .tag(instance.id)
                    }
                    .onDelete { offsets in
                        if let first = offsets.first {
                            entityToDelete = activeInstances[first]
                        }
                    }
                }
            }

            // Retired entities
            if !retiredInstances.isEmpty {
                Section {
                    DisclosureGroup(
                        "\(retiredInstances.count) Retired",
                        isExpanded: $showRetired
                    ) {
                        ForEach(retiredInstances) { instance in
                            EntityCardRow(entity: instance, campaign: campaign)
                                .tag(instance.id)
                        }
                        .onDelete { offsets in
                            if let first = offsets.first {
                                entityToDelete = retiredInstances[first]
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle(entityType.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingNewEntity = true
                } label: {
                    Label("New \(entityType.name)", systemImage: "plus")
                }
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    showingTypeEditor = true
                } label: {
                    Label("Edit Type", systemImage: "gearshape")
                }
            }
        }
        .overlay {
            if entityType.allInstances.isEmpty {
                QuillEmptyState(
                    icon: entityType.iconName,
                    title: "No \(entityType.name) Yet",
                    message: "Type a name above or tap + to create your first \(entityType.name.lowercased()).",
                    buttonTitle: "New \(entityType.name)",
                    action: { showingNewEntity = true }
                )
            }
        }
        .sheet(isPresented: $showingNewEntity) {
            NewEntityView(entityType: entityType, campaign: campaign)
        }
        .sheet(isPresented: $showingTypeEditor) {
            NavigationStack {
                EntityTypeEditorView(entityType: entityType, campaign: campaign)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingTypeEditor = false }
                        }
                    }
            }
        }
        .confirmationDialog(
            "Delete Entity",
            isPresented: .init(
                get: { entityToDelete != nil },
                set: { if !$0 { entityToDelete = nil } }
            ),
            presenting: entityToDelete
        ) { entity in
            Button("Delete \"\(entity.name)\"", role: .destructive) {
                if selectedEntityID == entity.id {
                    selectedEntityID = nil
                }
                modelContext.delete(entity)
                entityToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                entityToDelete = nil
            }
        } message: { entity in
            Text("This will permanently delete \"\(entity.name)\" and all its property values.")
        }
    }

    private var activeInstances: [EntityInstance] {
        entityType.allInstances
            .filter { !$0.isRetired }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var retiredInstances: [EntityInstance] {
        entityType.allInstances
            .filter { $0.isRetired }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Entity Card Row (Enriched)

struct EntityCardRow: View {
    let entity: EntityInstance
    let campaign: Campaign

    var body: some View {
        HStack(spacing: 12) {
            // Type icon with color
            if let entityType = entity.entityType {
                EntityTypeBadge(entityType, size: 34)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entity.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(entity.isRetired ? .secondary : .primary)
                        .lineLimit(1)
                    if entity.isRetired {
                        RetiredBadge()
                    }
                }

                // Description excerpt or property preview
                if !entity.instanceDescription.isEmpty {
                    Text(entity.instanceDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    // Show key property values as compact preview
                    let preview = keyPropertyPreview
                    if !preview.isEmpty {
                        Text(preview)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            // Stat pills for key numeric/enum values
            HStack(spacing: 4) {
                ForEach(statPills.prefix(3), id: \.label) { pill in
                    StatPill(label: pill.label, value: pill.value)
                }
            }
        }
        .padding(.vertical, 3)
        .opacity(entity.isRetired ? 0.6 : 1.0)
    }

    private var keyPropertyPreview: String {
        entity.allPropertyValues
            .filter { $0.hasValue }
            .prefix(3)
            .compactMap { val in
                guard let def = val.propertyDefinition else { return nil }
                return "\(def.name): \(val.displayString)"
            }
            .joined(separator: " · ")
    }

    private struct PillData: Hashable {
        let label: String
        let value: String
    }

    private var statPills: [PillData] {
        guard let entityType = entity.entityType else { return [] }
        let allDefs = entityType.allPropertyDefinitions(from: campaign)

        return allDefs
            .filter { def in
                switch def.propertyType {
                case .number, .dieValue, .enumeration:
                    return entity.value(for: def)?.hasValue ?? false
                case .computed:
                    return def.formula != nil
                default:
                    return false
                }
            }
            .prefix(4)
            .compactMap { def in
                if def.propertyType == .computed, let formula = def.formula {
                    let display = ComputedPropertyEvaluator.displayString(
                        formula: formula,
                        entity: entity,
                        campaign: campaign
                    )
                    return PillData(label: def.name, value: display)
                }
                guard let val = entity.value(for: def) else { return nil }
                return PillData(label: def.name, value: val.displayString)
            }
    }
}

// MARK: - New Entity (Sheet — kept for description/multi-field creation)

struct NewEntityView: View {
    let entityType: EntityType
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("\(entityType.name) Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Properties") {
                    let allDefs = entityType.allPropertyDefinitions(from: campaign)
                    if allDefs.isEmpty {
                        Text("No properties defined. Add trait groups or inline properties to the entity type.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("You can fill in property values after creation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(allDefs) { def in
                            Label(def.name, systemImage: def.propertyType.iconName)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("New \(entityType.name)")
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
        .frame(minWidth: 400, minHeight: 300)
        #endif
    }

    private func create() {
        let instance = EntityInstance(
            name: name.trimmingCharacters(in: .whitespaces),
            entityType: entityType,
            campaign: campaign
        )
        instance.instanceDescription = description
        modelContext.insert(instance)
        dismiss()
    }
}

// MARK: - Entity Detail View (Refactored)

/// Refactored entity detail with:
/// - "Duplicate" action in the overflow menu (Phase 2.3)
/// - Tappable entity names in References and Timeline cards (Phase 2.5)
/// - QuillTheme spacing and background

struct EntityDetailView: View {
    @Bindable var entity: EntityInstance
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var showRetireConfirmation = false

    /// Optional callback for navigating to another entity (used by regular-width layout).
    /// In compact layout, NavigationLink handles this via the NavigationStack path.
    var onNavigateToEntity: ((EntityInstance) -> Void)?
    var onNavigateToDay: ((CalendarDate) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // ── Header ──
                entityHeader
                    .padding(.horizontal, QuillTheme.pageInset)
                    .padding(.top, 16)

                Divider()
                    .padding(.horizontal, QuillTheme.pageInset)

                // ── Trait Group Cards ──
                if let entityType = entity.entityType {
                    let traitGroups = entityType.resolvedTraitGroups(from: campaign)

                    ForEach(traitGroups) { group in
                        traitGroupCard(group)
                    }

                    // Inline properties card
                    if !entityType.sortedInlineProperties.isEmpty {
                        SectionCard(
                            title: entityType.name,
                            icon: entityType.iconName,
                            accentColor: Color(hex: entityType.colorHex)
                        ) {
                            ForEach(Array(entityType.sortedInlineProperties.enumerated()), id: \.element.id) { index, def in
                                PropertyRow(showDivider: index < entityType.sortedInlineProperties.count - 1) {
                                    PropertyValueEditorView(
                                        entity: entity,
                                        definition: def,
                                        campaign: campaign
                                    )
                                }
                            }
                        }
                        .padding(.horizontal, QuillTheme.pageInset)
                    }
                }

                // ── Cross-References Card ──
                referencesCard
                    .padding(.horizontal, QuillTheme.pageInset)

                // ── Timeline Card (Event Backlinks) ──
                timelineCard
                    .padding(.horizontal, QuillTheme.pageInset)

                // ── Metadata Card ──
                SectionCard(title: "Info", icon: "info.circle") {
                    VStack(spacing: 8) {
                        metadataRow("Type", value: entity.entityType?.name ?? "Unknown")
                        metadataRow("Created", value: entity.createdAt.formatted(date: .abbreviated, time: .shortened))
                        metadataRow("Modified", value: entity.modifiedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                .padding(.horizontal, QuillTheme.pageInset)

                Spacer(minLength: 40)
            }
        }
        .background(QuillTheme.canvasBackground)
        .navigationTitle(entity.name)
        .onChange(of: entity.name) { _, _ in entity.modifiedAt = Date() }
        .confirmationDialog(
            "Retire \(entity.name)?",
            isPresented: $showRetireConfirmation,
            titleVisibility: .visible
        ) {
            Button("Retire", role: .destructive) {
                entity.retire()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Retired entities remain visible but are visually muted. This can be undone.")
        }
    }

    // MARK: - Header

    @ViewBuilder
    private var entityHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                if let entityType = entity.entityType {
                    EntityTypeBadge(entityType, size: 48)
                }

                VStack(alignment: .leading, spacing: 4) {
                    TextField("Name", text: $entity.name)
                        .font(.title2.weight(.bold))
                        .textFieldStyle(.plain)

                    HStack(spacing: 8) {
                        if let typeName = entity.entityType?.name {
                            Text(typeName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if entity.isRetired {
                            RetiredBadge()
                        }
                    }
                }

                Spacer()

                // Overflow menu with Duplicate, Retire/Restore
                if !campaign.isReadOnly {
                    Menu {
                        // Duplicate
                        Button {
                            duplicateEntity()
                        } label: {
                            Label("Duplicate", systemImage: "doc.on.doc")
                        }

                        Divider()

                        if entity.isRetired {
                            Button {
                                entity.unretire()
                            } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                        } else {
                            Button(role: .destructive) {
                                showRetireConfirmation = true
                            } label: {
                                Label("Retire", systemImage: "archivebox")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 24)
                }
            }

            TextField("Description...", text: $entity.instanceDescription, axis: .vertical)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .textFieldStyle(.plain)
                .lineLimit(1...6)
        }
    }

    // MARK: - Duplicate Entity (Phase 2.3)

    private func duplicateEntity() {
        guard let entityType = entity.entityType else { return }

        let copy = EntityInstance(
            name: "\(entity.name) (Copy)",
            entityType: entityType,
            campaign: campaign
        )
        copy.instanceDescription = entity.instanceDescription

        modelContext.insert(copy)

        // Copy all property values
        for originalValue in entity.allPropertyValues {
            guard let def = originalValue.propertyDefinition else { continue }
            let newValue = PropertyValue(propertyDefinition: def)
            newValue.entityInstance = copy
            newValue.numberValue = originalValue.numberValue
            newValue.textValue = originalValue.textValue
            newValue.boolValue = originalValue.boolValue
            newValue.dieTypeRaw = originalValue.dieTypeRaw
            newValue.dieQuantity = originalValue.dieQuantity
            newValue.enumValue = originalValue.enumValue
            newValue.trackFilledSegments = originalValue.trackFilledSegments
            newValue.referenceEntityID = originalValue.referenceEntityID
            newValue.multiReferenceData = originalValue.multiReferenceData
            modelContext.insert(newValue)
        }

        // Copy visibility overrides
        copy.visibilityOverrides = entity.visibilityOverrides

        campaign.modifiedAt = Date()

        // Navigate to the new entity
        onNavigateToEntity?(copy)
    }

    // MARK: - Trait Group Card

    @ViewBuilder
    private func traitGroupCard(_ group: TraitGroup) -> some View {
        let properties = group.sortedProperties
        let visibility = entity.effectiveVisibility(for: group)

        SectionCard(
            title: group.name,
            icon: nil,
            headerAccessory: {
                VisibilityBadge(visibility: visibility)
            },
            content: {
                ForEach(Array(properties.enumerated()), id: \.element.id) { index, def in
                    PropertyRow(showDivider: index < properties.count - 1) {
                        PropertyValueEditorView(
                            entity: entity,
                            definition: def,
                            campaign: campaign
                        )
                    }
                }
            }
        )
        .padding(.horizontal, QuillTheme.pageInset)
    }

    // MARK: - Timeline Card (Event Backlinks) — Tappable (Phase 2.5)

    @ViewBuilder
    private var timelineCard: some View {
        let linkedEvents = campaign.allEvents
            .filter { $0.entityReferenceIDs.contains(entity.id) }
            .sorted { a, b in
                guard let ad = a.startDate else { return false }
                guard let bd = b.startDate else { return true }
                if ad.year != bd.year { return ad.year < bd.year }
                if ad.monthIndex != bd.monthIndex { return ad.monthIndex < bd.monthIndex }
                return ad.day < bd.day
            }

        if !linkedEvents.isEmpty {
            SectionCard(
                title: "Timeline (\(linkedEvents.count))",
                icon: "calendar.badge.clock"
            ) {
                ForEach(Array(linkedEvents.enumerated()), id: \.element.id) { index, event in
                    VStack(alignment: .leading, spacing: 0) {
                        // Tappable event row — navigates to calendar day
                        Button {
                            if let day = event.startDate {
                                onNavigateToDay?(day)
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                if let eventType = event.resolvedEventType(in: campaign) {
                                    Circle()
                                        .fill(Color(hex: eventType.colorHex))
                                        .frame(width: 8, height: 8)
                                        .padding(.top, 5)
                                } else {
                                    Circle()
                                        .fill(event.category == .session ? Color.blue : Color.orange)
                                        .frame(width: 8, height: 8)
                                        .padding(.top, 5)
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(event.name)
                                            .font(.subheadline.weight(.medium))
                                        Spacer()
                                        if let eventType = event.resolvedEventType(in: campaign) {
                                            Label(eventType.name, systemImage: eventType.iconName)
                                                .font(.caption2)
                                                .foregroundStyle(Color(hex: eventType.colorHex))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(.fill.tertiary)
                                                .clipShape(Capsule())
                                        }
                                    }

                                    if let start = event.startDate {
                                        HStack(spacing: 4) {
                                            Image(systemName: "calendar")
                                                .font(.caption2)
                                            Text(start.displayString(in: campaign.calendarSystem))
                                                .font(.caption)
                                            if let end = event.endDate {
                                                Text("→ \(end.displayString(in: campaign.calendarSystem))")
                                                    .font(.caption)
                                            }
                                        }
                                        .foregroundStyle(.secondary)
                                    }

                                    if !event.eventDescription.isEmpty {
                                        Text(event.eventDescription)
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(2)
                                    }

                                    if let clock = event.associatedClock(in: campaign) {
                                        HStack(spacing: 4) {
                                            ClockFace(
                                                fills: clock.segmentFills,
                                                total: clock.totalSegments,
                                                size: 16
                                            )
                                            Text(clock.name)
                                                .font(.caption2)
                                            Text("(\(clock.filledCount)/\(clock.totalSegments))")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.top, 2)
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)

                        if index < linkedEvents.count - 1 {
                            Divider().opacity(0.5)
                        }
                    }
                }
            }
        }
    }

    // MARK: - References Card — Tappable (Phase 2.5)

    @ViewBuilder
    private var referencesCard: some View {
        let refValues = entity.allPropertyValues.filter {
            $0.propertyDefinition?.propertyType == .reference && $0.referenceEntityID != nil
        }
        let referencedBy = campaign.allEntityInstances.filter { other in
            other.id != entity.id && other.allPropertyValues.contains { val in
                val.referenceEntityID == entity.id ||
                val.multiReferenceIDs.contains(entity.id)
            }
        }

        if !refValues.isEmpty || !referencedBy.isEmpty {
            SectionCard(title: "References", icon: "link") {
                VStack(spacing: 0) {
                    // Outgoing references
                    ForEach(refValues) { val in
                        if let defName = val.propertyDefinition?.name,
                           let refID = val.referenceEntityID,
                           let target = campaign.allEntityInstances.first(where: { $0.id == refID }) {
                            PropertyRow(showDivider: true) {
                                Button {
                                    onNavigateToEntity?(target)
                                } label: {
                                    HStack {
                                        Text(defName)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        HStack(spacing: 6) {
                                            if let targetType = target.entityType {
                                                Image(systemName: targetType.iconName)
                                                    .font(.caption)
                                                    .foregroundStyle(Color(hex: targetType.colorHex))
                                            }
                                            Text(target.name)
                                                .font(.subheadline)
                                            Image(systemName: "chevron.right")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Incoming references (referenced by)
                    if !referencedBy.isEmpty {
                        ForEach(Array(referencedBy.enumerated()), id: \.element.id) { index, other in
                            PropertyRow(showDivider: index < referencedBy.count - 1) {
                                Button {
                                    onNavigateToEntity?(other)
                                } label: {
                                    HStack {
                                        Text("Referenced by")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                        Spacer()
                                        HStack(spacing: 6) {
                                            if let otherType = other.entityType {
                                                Image(systemName: otherType.iconName)
                                                    .font(.caption)
                                                    .foregroundStyle(Color(hex: otherType.colorHex))
                                            }
                                            Text(other.name)
                                                .font(.subheadline)
                                            Image(systemName: "chevron.right")
                                                .font(.caption2)
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Metadata Row

    private func metadataRow(_ label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
        }
    }
}


// MARK: - Property Value Editor

struct PropertyValueEditorView: View {
    @Bindable var entity: EntityInstance
    let definition: PropertyDefinition
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let value = ensureValue(for: definition)
        propertyEditor(value: value)
    }

    private func ensureValue(for definition: PropertyDefinition) -> PropertyValue {
        let value = entity.getOrCreateValue(for: definition)
        if value.propertyDefinition != nil && value.entityInstance == entity {
            modelContext.insert(value)
        }
        return value
    }

    @ViewBuilder
    private func propertyEditor(value: PropertyValue) -> some View {
        switch definition.propertyType {
        case .number:
            numberEditor(value: value)
        case .text:
            textEditor(value: value)
        case .boolean:
            booleanEditor(value: value)
        case .dieValue:
            dieValueEditor(value: value)
        case .enumeration:
            enumEditor(value: value)
        case .track:
            trackEditor(value: value)
        case .reference:
            referenceEditor(value: value)
        case .multiReference:
            multiReferenceEditor(value: value)
        case .computed:
            computedPropertyDisplay()
        }
    }

    // MARK: - Number

    @ViewBuilder
    private func numberEditor(value: PropertyValue) -> some View {
        HStack {
            Text(definition.name)
                .font(.subheadline)
            Spacer()
            TextField(
                "—",
                value: Binding(
                    get: { value.numberValue },
                    set: {
                        value.numberValue = $0
                        entity.modifiedAt = Date()
                    }
                ),
                format: definition.isDecimal
                    ? .number.precision(.fractionLength(1))
                    : .number.precision(.fractionLength(0))
            )
            .multilineTextAlignment(.trailing)
            .textFieldStyle(.plain)
            .frame(maxWidth: 80)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.fill.quaternary)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            #if !os(macOS)
            .keyboardType(definition.isDecimal ? .decimalPad : .numberPad)
            #endif
        }
        .softValidation(value: value.numberValue, min: definition.softMin, max: definition.softMax)
    }

    // MARK: - Text

    @ViewBuilder
    private func textEditor(value: PropertyValue) -> some View {
        if definition.isTag {
            HStack {
                Text(definition.name)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                TextField("—", text: Binding(
                    get: { value.textValue ?? "" },
                    set: {
                        value.textValue = $0.isEmpty ? nil : $0
                        entity.modifiedAt = Date()
                    }
                ))
                .multilineTextAlignment(.trailing)
                .textFieldStyle(.plain)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(definition.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Enter text...", text: Binding(
                    get: { value.textValue ?? "" },
                    set: {
                        value.textValue = $0.isEmpty ? nil : $0
                        entity.modifiedAt = Date()
                    }
                ), axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...6)
                .font(.subheadline)
            }
        }
    }

    // MARK: - Boolean

    @ViewBuilder
    private func booleanEditor(value: PropertyValue) -> some View {
        Toggle(definition.name, isOn: Binding(
            get: { value.boolValue ?? false },
            set: {
                value.boolValue = $0
                entity.modifiedAt = Date()
            }
        ))
        .font(.subheadline)
    }

    // MARK: - Die Value

    @ViewBuilder
    private func dieValueEditor(value: PropertyValue) -> some View {
        HStack {
            Text(definition.name)
                .font(.subheadline)
            Spacer()
            Picker("", selection: Binding(
                get: { value.dieQuantity ?? definition.defaultDieQuantity ?? 1 },
                set: {
                    value.dieQuantity = $0
                    entity.modifiedAt = Date()
                }
            )) {
                ForEach(1...10, id: \.self) { n in
                    Text("\(n)").tag(n)
                }
            }
            .labelsHidden()
            .frame(width: 50)

            Picker("", selection: Binding(
                get: { value.dieType ?? definition.defaultDieType ?? .d6 },
                set: {
                    value.dieType = $0
                    entity.modifiedAt = Date()
                }
            )) {
                ForEach(DieType.allCases) { die in
                    Text(die.rawValue).tag(die)
                }
            }
            .labelsHidden()
            .frame(width: 70)
        }
    }

    // MARK: - Enum

    @ViewBuilder
    private func enumEditor(value: PropertyValue) -> some View {
        HStack {
            Text(definition.name)
                .font(.subheadline)
            Spacer()
            Picker("", selection: Binding(
                get: { value.enumValue ?? "" },
                set: {
                    value.enumValue = $0.isEmpty ? nil : $0
                    entity.modifiedAt = Date()
                }
            )) {
                Text("—").tag("")
                ForEach(definition.enumOptions ?? [], id: \.self) { option in
                    Text(option).tag(option)
                }
            }
            .labelsHidden()
        }
    }

    // MARK: - Track

    @ViewBuilder
    private func trackEditor(value: PropertyValue) -> some View {
        let total = definition.trackSegments ?? 4
        let filled = value.trackFilledSegments ?? 0
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(definition.name)
                    .font(.subheadline)
                Spacer()
                Text("\(filled)/\(total)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            HStack(spacing: 3) {
                ForEach(0..<total, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 3)
                        .fill(index < filled ? Color.accentColor : Color.accentColor.opacity(0.12))
                        .frame(height: 20)
                        .onTapGesture {
                            let newFilled = index < filled ? index : index + 1
                            value.trackFilledSegments = newFilled
                            entity.modifiedAt = Date()
                        }
                }
            }
        }
    }

    // MARK: - Reference

    @ViewBuilder
    private func referenceEditor(value: PropertyValue) -> some View {
        HStack {
            Text(definition.name)
                .font(.subheadline)
            Spacer()
            Picker("", selection: Binding(
                get: { value.referenceEntityID },
                set: {
                    value.referenceEntityID = $0
                    entity.modifiedAt = Date()
                }
            )) {
                Text("None").tag(UUID?.none)
                ForEach(filteredEntitiesForReference) { instance in
                    HStack {
                        Text(instance.name)
                        if instance.isRetired {
                            Text("(retired)")
                        }
                    }
                    .tag(UUID?.some(instance.id))
                }
            }
            .labelsHidden()
        }
    }

    // MARK: - Multi-Reference

    @ViewBuilder
    private func multiReferenceEditor(value: PropertyValue) -> some View {
        MultiReferenceEditorView(
            entity: entity,
            value: value,
            definition: definition,
            campaign: campaign
        )
    }
    
    // MARK: - Computed

    @ViewBuilder
    private func computedPropertyDisplay() -> some View {
        HStack {
            Text(definition.name)
                .font(.subheadline)
            Spacer()
            if let formula = definition.formula {
                Text(ComputedPropertyEvaluator.displayString(
                    formula: formula,
                    entity: entity,
                    campaign: campaign
                ))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.fill.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            } else {
                Text("No formula")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var filteredEntitiesForReference: [EntityInstance] {
        var candidates = campaign.allEntityInstances.filter { $0.id != entity.id }
        if let allowedTypeID = definition.allowedEntityTypeID {
            candidates = candidates.filter { $0.entityType?.id == allowedTypeID }
        }
        return candidates.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}

// MARK: - Multi-Reference Editor

struct MultiReferenceEditorView: View {
    @Bindable var entity: EntityInstance
    @Bindable var value: PropertyValue
    let definition: PropertyDefinition
    let campaign: Campaign
    @State private var showingAddSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(definition.name)
                    .font(.subheadline)
                Spacer()
                Text("\(value.multiReferenceIDs.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.fill.tertiary, in: Capsule())
                Button {
                    showingAddSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(.accent)
                }
                .buttonStyle(.plain)
            }

            let resolved = value.resolvedReferences(in: campaign)
            if !resolved.isEmpty {
                ForEach(resolved, id: \.id) { linked in
                    HStack(spacing: 8) {
                        if let linkedType = linked.entityType {
                            Image(systemName: linkedType.iconName)
                                .foregroundStyle(Color(hex: linkedType.colorHex))
                                .font(.caption)
                                .frame(width: 18)
                        }

                        Text(linked.name)
                            .font(.subheadline)

                        Spacer()

                        if linked.isRetired {
                            RetiredBadge()
                        }

                        Button {
                            value.removeReference(linked.id)
                            entity.modifiedAt = Date()
                        } label: {
                            Image(systemName: "xmark.circle")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                }
                .onMove { source, destination in
                    value.moveReference(from: source, to: destination)
                    entity.modifiedAt = Date()
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            MultiReferenceAddSheet(
                entity: entity,
                value: value,
                definition: definition,
                campaign: campaign
            )
        }
    }
}

// MARK: - Multi-Reference Add Sheet

struct MultiReferenceAddSheet: View {
    @Bindable var entity: EntityInstance
    @Bindable var value: PropertyValue
    let definition: PropertyDefinition
    let campaign: Campaign
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(availableEntities) { candidate in
                    let isLinked = value.multiReferenceIDs.contains(candidate.id)
                    Button {
                        if isLinked {
                            value.removeReference(candidate.id)
                        } else {
                            value.addReference(candidate.id)
                        }
                        entity.modifiedAt = Date()
                    } label: {
                        HStack(spacing: 10) {
                            if let candidateType = candidate.entityType {
                                Image(systemName: candidateType.iconName)
                                    .foregroundStyle(Color(hex: candidateType.colorHex))
                                    .frame(width: 20)
                            }

                            VStack(alignment: .leading, spacing: 1) {
                                Text(candidate.name)
                                    .font(.body)
                                if candidate.isRetired {
                                    Text("Retired")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Spacer()

                            if isLinked {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.accent)
                            } else {
                                Image(systemName: "circle")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .searchable(text: $searchText, prompt: "Filter entities...")
            .navigationTitle("Add \(definition.name)")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 350)
        #endif
    }

    private var availableEntities: [EntityInstance] {
        var candidates = campaign.allEntityInstances.filter { $0.id != entity.id }

        if let allowedTypeID = definition.allowedEntityTypeID {
            candidates = candidates.filter { $0.entityType?.id == allowedTypeID }
        }

        if !searchText.isEmpty {
            candidates = candidates.filter {
                $0.name.localizedCaseInsensitiveContains(searchText)
            }
        }

        return candidates.sorted {
            // Linked items first, then alphabetical
            let aLinked = value.multiReferenceIDs.contains($0.id)
            let bLinked = value.multiReferenceIDs.contains($1.id)
            if aLinked != bLinked { return aLinked }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }
}
