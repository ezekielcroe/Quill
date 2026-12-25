import SwiftData
import SwiftUI

extension Tag.Color {
    var color: Color {
        switch self {
        case .gray: .gray
        case .blue: .blue
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        }
    }
}

/// Tag names in a row, each with a dot of its colour. Without any tags it
/// takes up no room.
struct TagNames: View {
    let tags: [Tag]?

    var body: some View {
        if let tags, !tags.isEmpty {
            HStack(spacing: 8) {
                ForEach(tags.sorted { $0.name < $1.name }) { tag in
                    HStack(spacing: 4) {
                        Circle().fill(tag.color.color).frame(width: 8, height: 8)
                        Text(tag.name).lineLimit(1)
                    }
                }
            }
            .font(.subheadline)
            .foregroundStyle(Color.secondary)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Chooses the tags on something, or adds a new one.
struct TagField: View {
    let item: any Taggable
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        LabeledContent("Tags") {
            TagMenu(tags: Binding(get: { item.tags ?? [] }, set: { tags in
                modelContext.performUndoable("Change Tags") { item.tags = tags }
            }), campaign: campaign)
        }
    }
}

struct TagMenu: View {
    @Binding var tags: [Tag]
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isNaming = false

    var body: some View {
        Menu {
            ForEach(campaign.sortedTags) { tag in
                Toggle(tag.name, isOn: Binding(get: { tags.contains(tag) }, set: { set(tag, $0) }))
            }
            Divider()
            Button("New Tag…", systemImage: "plus") { isNaming = true }
        } label: {
            if tags.isEmpty {
                Text("Add Tags")
            } else {
                #if os(macOS)
                // A Mac menu shows only the first piece of text in its label.
                Text(tags.map(\.name).sorted().joined(separator: ", "))
                #else
                TagNames(tags: tags)
                #endif
            }
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .sheet(isPresented: $isNaming) {
            NameSheet(title: "New Tag") { name in
                modelContext.performUndoable("Add Tag") { set(campaign.addTag(named: name), true) }
            }
        }
    }

    private func set(_ tag: Tag, _ isOn: Bool) {
        var changed = tags.filter { $0 != tag }
        if isOn { changed.append(tag) }
        tags = changed
    }
}

extension Campaign {
    /// The tag with this name, made if there isn't one yet. New tags take
    /// the colour used least.
    func addTag(named name: String) -> Tag {
        let existing = tags ?? []
        if let match = existing.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return match
        }
        let color = Tag.Color.allCases.min { first, second in
            existing.count { $0.color == first } < existing.count { $0.color == second }
        }
        let tag = Tag(name: name, color: color ?? .gray)
        modelContext?.insert(tag)
        tag.campaign = self
        return tag
    }
}

/// Renames, recolours and deletes tags, in Settings.
struct TagsSection: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isNaming = false

    var body: some View {
        Section {
            ForEach(campaign.sortedTags) { TagRow(tag: $0) }
            Button("New Tag", systemImage: "plus") { isNaming = true }
                .sheet(isPresented: $isNaming) {
                    NameSheet(title: "New Tag") { name in
                        modelContext.performUndoable("Add Tag") { _ = campaign.addTag(named: name) }
                    }
                }
        } header: {
            Text("Tags")
        } footer: {
            Text("Only you can see tags. Players never do.")
        }
    }
}

private struct TagRow: View {
    let tag: Tag

    @Environment(\.modelContext) private var modelContext
    @State private var isConfirming = false

    var body: some View {
        HStack {
            Circle().fill(tag.color.color).frame(width: 12, height: 12).accessibilityHidden(true)
            NameField(for: tag, \.name, kind: "Tag").labelsHidden()
            Picker("Colour of \(tag.name)", selection: Binding(get: { tag.color }, set: { color in
                modelContext.performUndoable("Change Tag Colour") { tag.color = color }
            })) {
                ForEach(Tag.Color.allCases) { Text($0.name).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            Button("Delete \(tag.name)…", systemImage: "trash", role: .destructive) { isConfirming = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .rowTapTarget()
        }
        .alert("Delete the tag “\(tag.name)”?", isPresented: $isConfirming) {
            Button("Delete Tag", role: .destructive) {
                modelContext.performForGood { modelContext.delete(tag) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Everything that has it is kept. You can't undo this.")
        }
    }
}
