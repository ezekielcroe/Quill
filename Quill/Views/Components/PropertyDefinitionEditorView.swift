//
//  options.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI
import SwiftData

// MARK: - Property Definition Editor (Refactored)

/// Refactored property editor with:
/// - Editable enum options (add, remove, reorder) — replaces "recreate to change" message
/// - Consistent QuillTheme styling

struct PropertyDefinitionEditorView: View {
    @Bindable var property: PropertyDefinition
    var campaign: Campaign

    // Enum editing state
    @State private var newEnumOption = ""

    var body: some View {
        Form {
            Section("Details") {
                TextField("Name", text: $property.name)
                TextField("Description", text: $property.propertyDescription, axis: .vertical)
                    .lineLimit(2...6)
                LabeledContent("Type", value: property.propertyType.displayName)
            }

            Section("Visibility") {
                Picker("Visibility", selection: Binding(
                    get: { property.visibility },
                    set: { property.visibility = $0 }
                )) {
                    ForEach(Visibility.allCases) { v in
                        Label(v.displayName, systemImage: v.iconName).tag(v)
                    }
                }
            }

            // Type-specific options
            typeSpecificOptions
        }
        .navigationTitle(property.name)
    }

    // MARK: - Type-Specific Options

    @ViewBuilder
    private var typeSpecificOptions: some View {
        switch property.propertyType {
        case .number:
            Section("Number Options") {
                Toggle("Decimal values", isOn: $property.isDecimal)
                HStack {
                    TextField("Soft Min", value: $property.softMin, format: .number)
                    TextField("Soft Max", value: $property.softMax, format: .number)
                }
            }

        case .text:
            Section("Text Options") {
                Toggle("Mechanical tag", isOn: $property.isTag)
            }

        case .enumeration:
            enumOptionsEditor

        case .track:
            Section("Track Options") {
                Stepper(
                    "Segments: \(property.trackSegments ?? 4)",
                    value: Binding(
                        get: { property.trackSegments ?? 4 },
                        set: { property.trackSegments = $0 }
                    ),
                    in: 1...20
                )
            }

        case .dieValue:
            Section("Die Options") {
                Picker("Default Die", selection: Binding(
                    get: { property.defaultDieType ?? .d6 },
                    set: { property.defaultDieType = $0 }
                )) {
                    ForEach(DieType.allCases) { die in
                        Text(die.rawValue).tag(die)
                    }
                }
            }

        case .reference, .multiReference:
            Section(property.propertyType == .multiReference ? "Multi-Reference Options" : "Reference Options") {
                if !campaign.allEntityTypes.isEmpty {
                    Picker("Constrain to Type", selection: Binding(
                        get: { property.allowedEntityTypeID },
                        set: { property.allowedEntityTypeID = $0 }
                    )) {
                        Text("Any Entity Type").tag(UUID?.none)
                        ForEach(campaign.allEntityTypes.sorted(by: { $0.sortOrder < $1.sortOrder })) { type in
                            Label(type.name, systemImage: type.iconName).tag(UUID?.some(type.id))
                        }
                    }
                } else {
                    Text("Create entity types first to enable type constraints.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

        case .boolean:
            EmptyView()

        case .computed:
            Section("Formula") {
                TextField("e.g. floor(({Strength} - 10) / 2)", text: Binding(
                    get: { property.formula ?? "" },
                    set: { property.formula = $0.isEmpty ? nil : $0 }
                ), axis: .vertical)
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

    // MARK: - Editable Enum Options (Phase 2.4)

    @ViewBuilder
    private var enumOptionsEditor: some View {
        Section("Options") {
            let options = property.enumOptions ?? []

            if options.isEmpty {
                Text("No options defined yet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .font(.caption)
                            .foregroundStyle(.tertiary)

                        Text(option)
                            .font(.subheadline)

                        Spacer()

                        Button {
                            removeEnumOption(at: index)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .onMove(perform: moveEnumOptions)
            }

            // Add new option
            HStack(spacing: 8) {
                TextField("New option...", text: $newEnumOption)
                    .textFieldStyle(.plain)
                    .onSubmit { addEnumOption() }

                Button { addEnumOption() } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(.accent)
                }
                .buttonStyle(.plain)
                .disabled(newEnumOption.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if !options.isEmpty {
                Text("\(options.count) option\(options.count == 1 ? "" : "s"). Drag to reorder.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func addEnumOption() {
        let trimmed = newEnumOption.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        var options = property.enumOptions ?? []
        // Avoid duplicates
        guard !options.contains(trimmed) else {
            newEnumOption = ""
            return
        }
        options.append(trimmed)
        property.enumOptions = options
        newEnumOption = ""
    }

    private func removeEnumOption(at index: Int) {
        var options = property.enumOptions ?? []
        guard options.indices.contains(index) else { return }
        options.remove(at: index)
        property.enumOptions = options
    }

    private func moveEnumOptions(from source: IndexSet, to destination: Int) {
        var options = property.enumOptions ?? []
        options.move(fromOffsets: source, toOffset: destination)
        property.enumOptions = options
    }
}
