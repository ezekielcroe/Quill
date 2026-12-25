import SwiftData
import SwiftUI

/// Something with a screen of its own, which can be archived or deleted.
protocol KeptRecord: PersistentModel, Archivable {
    static var kind: String { get }
    /// What else changes when one is deleted.
    static var deletionNote: String { get }
    var displayName: String { get }
}

/// The pieces that events, threads, tracks and handouts have in common.
protocol LibraryRecord: KeptRecord, Shareable {}

extension LibraryRecord {
    var displayName: String { name }
}

extension Note: KeptRecord {
    static var kind: String { "Note" }
    static var deletionNote: String { "Whatever you made from it is kept." }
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
        VStack(alignment: .leading, spacing: 2) {
            Text("Name").font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
            NameField(for: record, \.name, kind: Record.kind)
                .labelsHidden()
                .font(.story(.title2, weight: .semibold))
        }
        .padding(.vertical, 4)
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
            let isShared = record.audience.kind != .gmOnly
            HeldField(text: record.text, action: "Change Text", isHeld: isShared, offersUpdate: isShared) { record.set(\.text, to: $0) } field: {
                TextEditor(text: $0)
                    .font(.story(.body))
                    .growsWithText(from: 120)
                    .accessibilityLabel("Text")
            }
        } header: {
            Text("Text")
        } footer: {
            Text("Anyone who can see this \(Record.kind.lowercased()) can read the text.")
        }
    }
}

// MARK: - Links

/// The records linked to this one, with a checklist for changing them.
struct LinkedRecordsSection<Item: LibraryRecord>: View {
    let linked: [Item]
    let candidates: [Item]
    let campaign: Campaign
    let toggle: (Item) -> Void

    @State private var isChoosing = false

    var body: some View {
        Section("\(Item.kind)s") {
            ForEach(linked.filter { !$0.isArchived }, id: \.id) { LinkedRecordRow(item: $0, campaign: campaign) }
            Button("Choose \(Item.kind)s", systemImage: "link") { isChoosing = true }
                .sheet(isPresented: $isChoosing) {
                    LinkChecklist(title: "Choose \(Item.kind)s",
                                  groups: [LinkGroup(title: "\(Item.kind)s", records: candidates)],
                                  linkedIDs: Set(linked.map(\.id))) { id in
                        if let item = candidates.first(where: { $0.id == id }) { toggle(item) }
                    }
                }
        }
    }
}

/// The ideas in the bank behind a record. Players never see these.
struct NotesSection: View {
    let item: any Shareable
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isChoosing = false

    var body: some View {
        let linked = item.notes ?? []
        let candidates = (campaign.notes ?? []).newestFirst
        Section {
            ForEach(linked.filter { !$0.isArchived }.newestFirst) { note in
                RowLink(to: .note(note.id)) {
                    Text(note.displayName)
                        .font(.story(.body))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Button("Choose Notes", systemImage: "link") { isChoosing = true }
                .sheet(isPresented: $isChoosing) {
                    LinkChecklist(title: "Choose Notes", groups: [LinkGroup(title: "Notes", notes: candidates)],
                                  linkedIDs: Set(linked.map(\.id))) { id in
                        guard let note = candidates.first(where: { $0.id == id }) else { return }
                        modelContext.performUndoable("Change Notes") { item.toggleLink(to: note) }
                    }
                }
        } header: {
            Text("From your bank")
        } footer: {
            Text("Only you can see these.")
        }
    }
}

extension Shareable {
    func toggleLink(to note: Note) {
        var linked = notes ?? []
        if linked.contains(note) { linked.removeAll { $0 == note } } else { linked.append(note) }
        notes = linked
    }
}

struct LinkedRecordRow: View {
    let item: any Shareable
    let campaign: Campaign
    var showsIcon = false

    var body: some View {
        let destination = Destination.record(item)
        RowLink(to: destination) {
            if showsIcon {
                Image(systemName: destination.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 24)
                    .accessibilityLabel(destination.label)
            }
            NameAndAudience(audience: item.audience, campaign: campaign, isArchived: item.isArchived) {
                Text(item.name).font(.story(.body))
            }
        }
    }
}

/// What a row is about, with who can see it at the far end. Very large text
/// puts that on a line of its own.
struct NameAndAudience<Name: View>: View {
    let audience: Audience
    let campaign: Campaign
    var isArchived = false
    @ViewBuilder let name: Name

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout())
        layout {
            name.frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                if isArchived { ArchivedLabel() }
                AudienceLabel(audience: audience, campaign: campaign)
            }
        }
    }
}

struct ArchivedLabel: View {
    var body: some View { Text("Archived").font(.subheadline).foregroundStyle(.secondary) }
}

/// Things that can be linked, under one heading.
struct LinkGroup: Identifiable {
    struct Choice: Identifiable {
        let id: UUID
        let name: String
    }

    let title: String
    let choices: [Choice]
    var id: String { title }

    init(title: String, records: [any Shareable]) {
        self.title = title
        choices = records.filter { !$0.isArchived }.map { Choice(id: $0.id, name: $0.name) }
    }

    init(title: String, notes: [Note]) {
        self.title = title
        choices = notes.filter { !$0.isArchived }.map { Choice(id: $0.id, name: $0.displayName) }
    }
}

struct LinkChecklist: View {
    let title: String
    let groups: [LinkGroup]
    let linkedIDs: Set<UUID>
    let toggle: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        let matches = groups.map { group in
            (title: group.title,
             choices: group.choices.filter { searchText.isEmpty || $0.name.localizedStandardContains(searchText) })
        }
        .filter { !$0.choices.isEmpty }
        NavigationStack {
            List {
                ForEach(matches, id: \.title) { group in
                    Section {
                        ForEach(group.choices) { choice in
                            Toggle(isOn: Binding(get: { linkedIDs.contains(choice.id) }, set: { _ in toggle(choice.id) })) {
                                Text(choice.name).font(.story(.body)).lineLimit(2)
                            }
                        }
                    } header: {
                        if groups.count > 1 { Text(group.title) }
                    }
                }
            }
            .overlay {
                if groups.allSatisfy(\.choices.isEmpty) {
                    let kinds = groups.map { $0.title.lowercased() }.formatted(.list(type: .or))
                    EmptyHint(icon: "link", title: "No \(kinds) yet",
                              message: "Add one first, then come back to choose it here.")
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText)
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .sheetSize(width: 380, height: 400)
    }
}

// MARK: - Archive and delete

extension View {
    /// Archive and Delete when a row is long-pressed or right-clicked.
    func recordMenu<Record: KeptRecord>(for record: Record) -> some View {
        modifier(RecordRowMenu(record: record))
    }

    /// Archive and Delete in the toolbar of the record's own screen.
    func recordActions<Record: KeptRecord>(for record: Record) -> some View {
        modifier(RecordScreenMenu(record: record))
    }
}

private struct RecordRowMenu<Record: KeptRecord>: ViewModifier {
    let record: Record
    @State private var isConfirming = false

    func body(content: Content) -> some View {
        content
            .contextMenu { RecordActions(record: record, isConfirming: $isConfirming) }
            .modifier(DeleteConfirmation(record: record, isConfirming: $isConfirming))
    }
}

private struct RecordScreenMenu<Record: KeptRecord>: ViewModifier {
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
            .safeAreaInset(edge: .top) {
                if record.isArchived {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("This \(Record.kind.lowercased()) is archived")
                            if isShared {
                                Text("Players can't see it. If you restore it, it comes back as GM Only.").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        ArchiveButton(record: record).labelStyle(.titleOnly).padding(.trailing, 8)
                    }
                    .buttonStyle(.borderless)
                    .barFrame()
                    .padding(.vertical, 8)
                }
            }
            .modifier(DeleteConfirmation(record: record, isConfirming: $isConfirming) { router.close() })
            .onDisappear {
                modelContext.saveChanges()
            }
    }

    private var isShared: Bool { (record as? any Shareable).map { $0.audience.kind != .gmOnly } ?? false }
}

private struct RecordActions<Record: KeptRecord>: View {
    let record: Record
    @Binding var isConfirming: Bool

    var body: some View {
        ArchiveButton(record: record)
        Button("Delete…", systemImage: "trash", role: .destructive) { isConfirming = true }
    }
}

private struct ArchiveButton<Record: KeptRecord>: View {
    let record: Record
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let action = record.isArchived ? "Restore" : "Archive"
        Button(action, systemImage: "archivebox") {
            modelContext.performUndoable("\(action) \(Record.kind)") {
                if record.isArchived { ShareService.restore(record, context: modelContext) } else { record.isArchived = true }
            }
        }
    }
}

private struct DeleteConfirmation<Record: KeptRecord>: ViewModifier {
    let record: Record
    @Binding var isConfirming: Bool
    var beforeDeleting: () -> Void = {}
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content.alert("Delete “\(record.displayName)”?", isPresented: $isConfirming) {
            Button("Delete \(Record.kind)", role: .destructive) {
                beforeDeleting()
                modelContext.performForGood { modelContext.delete(record) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(Record.deletionNote) You can't undo this. To put it away instead, archive it.")
        }
    }
}
