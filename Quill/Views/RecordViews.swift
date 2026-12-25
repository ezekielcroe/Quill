import SwiftData
import SwiftUI

/// The pieces that events, threads, tracks and handouts have in common.
protocol LibraryRecord: PersistentModel, Shareable {
    static var kind: String { get }
    /// What else changes when one is deleted.
    static var deletionNote: String { get }
}

extension CalendarEvent: LibraryRecord {
    static var kind: String { "Event" }
    static var deletionNote: String { "Its threads and handouts are kept." }
}

extension StoryThread: LibraryRecord {
    static var kind: String { "Thread" }
    static var deletionNote: String { "Its tracks are deleted too. Events and handouts are kept." }
}

extension Track: LibraryRecord {
    static var kind: String { "Track" }
    static var deletionNote: String { "Its history is deleted too." }
}

extension Handout: LibraryRecord {
    static var kind: String { "Handout" }
    static var deletionNote: String { "Its picture is deleted too, and players can no longer open it." }
}

// MARK: - Editing

/// The name, tags and visibility at the top of a record's screen.
struct RecordHeader<Record: LibraryRecord>: View {
    let record: Record
    let campaign: Campaign

    var body: some View {
        TextField("Name", text: edited(record, \.name))
            .font(.title3.weight(.semibold))
        if let taggable = record as? any Taggable {
            TagField(item: taggable, campaign: campaign)
        }
        LabeledContent {
            ShareMenu(item: record, campaign: campaign).rowTapTarget()
        } label: {
            // The menu says this itself.
            Text("Visible to").accessibilityHidden(true)
        }
    }
}

/// The text players read once the record is shared with them.
struct RecordTextSection<Record: LibraryRecord>: View {
    let record: Record

    var body: some View {
        Section {
            TextEditor(text: edited(record, \.text))
                .font(.body)
                .frame(minHeight: 120)
                .accessibilityLabel("Text")
        } header: {
            Text("Text")
        } footer: {
            Text("Anyone who can see this \(Record.kind.lowercased()) can read the text.")
        }
    }
}

/// A binding that also marks the record as changed.
func edited<Record: Shareable>(_ record: Record, _ keyPath: ReferenceWritableKeyPath<Record, String>) -> Binding<String> {
    Binding(get: { record[keyPath: keyPath] },
            set: { record[keyPath: keyPath] = $0; record.touch() })
}

// MARK: - Links

/// The records linked to this one, with a checklist for changing them.
struct LinkedRecordsSection<Item: LibraryRecord>: View {
    let linked: [Item]
    let candidates: [Item]
    let campaign: Campaign
    let destination: (UUID) -> Destination
    let toggle: (Item) -> Void

    @State private var isChoosing = false

    var body: some View {
        Section("\(Item.kind)s") {
            ForEach(linked.filter { !$0.isArchived }, id: \.id) { item in
                LinkedRecordRow(item: item, campaign: campaign, destination: destination(item.id))
            }
            Button("Choose \(Item.kind)s", systemImage: "link") { isChoosing = true }
                .sheet(isPresented: $isChoosing) {
                    LinkChecklist(items: candidates.filter { !$0.isArchived },
                                  linkedIDs: Set(linked.map(\.id)), toggle: toggle)
                }
        }
    }
}

/// A button, because a NavigationLink to a screen that is already open stays
/// highlighted.
private struct LinkedRecordRow<Item: LibraryRecord>: View {
    let item: Item
    let campaign: Campaign
    let destination: Destination

    @Environment(Router.self) private var router

    var body: some View {
        Button {
            router.open(destination)
        } label: {
            HStack {
                Text(item.name)
                Spacer()
                AudienceLabel(audience: item.audience, campaign: campaign)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.row)
    }
}

private struct LinkChecklist<Item: LibraryRecord>: View {
    let items: [Item]
    let linkedIDs: Set<UUID>
    let toggle: (Item) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        let matches = items.filter { searchText.isEmpty || $0.name.localizedStandardContains(searchText) }
        NavigationStack {
            List(matches, id: \.id) { item in
                Toggle(item.name, isOn: Binding(get: { linkedIDs.contains(item.id) }, set: { _ in toggle(item) }))
            }
            .overlay {
                if items.isEmpty {
                    EmptyHint(icon: "link", title: "No \(Item.kind.lowercased())s yet",
                              message: "Add one first, then come back to choose it here.")
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText)
            .navigationTitle("Choose \(Item.kind)s")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }
}

// MARK: - Archive and delete

extension View {
    /// Archive and Delete when a row is long-pressed or right-clicked.
    func recordMenu<Record: LibraryRecord>(for record: Record) -> some View {
        modifier(RecordRowMenu(record: record))
    }

    /// Archive and Delete in the toolbar of the record's own screen.
    func recordActions<Record: LibraryRecord>(for record: Record) -> some View {
        modifier(RecordScreenMenu(record: record))
    }
}

private struct RecordRowMenu<Record: LibraryRecord>: ViewModifier {
    let record: Record
    @State private var isConfirming = false

    func body(content: Content) -> some View {
        content
            .contextMenu { RecordActions(record: record, isConfirming: $isConfirming) }
            .modifier(DeleteConfirmation(record: record, isConfirming: $isConfirming))
    }
}

private struct RecordScreenMenu<Record: LibraryRecord>: ViewModifier {
    let record: Record
    @State private var isConfirming = false
    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItemGroup(placement: .secondaryAction) {
                    RecordActions(record: record, isConfirming: $isConfirming)
                }
            }
            .modifier(DeleteConfirmation(record: record, isConfirming: $isConfirming) { router.close() })
            .onDisappear {
                if modelContext.hasChanges { try? modelContext.save() }
            }
    }
}

private struct RecordActions<Record: LibraryRecord>: View {
    let record: Record
    @Binding var isConfirming: Bool
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Button(record.isArchived ? "Restore" : "Archive", systemImage: "archivebox") {
            modelContext.performUndoable("\(record.isArchived ? "Restore" : "Archive") \(Record.kind)") {
                record.isArchived.toggle()
            }
        }
        Button("Delete…", systemImage: "trash", role: .destructive) { isConfirming = true }
    }
}

private struct DeleteConfirmation<Record: LibraryRecord>: ViewModifier {
    let record: Record
    @Binding var isConfirming: Bool
    var beforeDeleting: () -> Void = {}
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.alert("Delete “\(record.name)”?", isPresented: $isConfirming) {
            Button("Delete \(Record.kind)", role: .destructive) {
                beforeDeleting()
                modelContext.performUndoable("Delete \(Record.kind)") { modelContext.delete(record) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(Record.deletionNote)
        }
    }
}
