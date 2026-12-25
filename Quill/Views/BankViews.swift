import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// On an iPhone, Quill holds the bank and nothing else.
    @Entry var isBankOnly = false
}

// MARK: - List

private enum BankFilter: CaseIterable, Identifiable {
    case unused, used, all

    var id: Self { self }

    var name: String {
        switch self {
        case .unused: "Not used yet"
        case .used: "Used"
        case .all: "All"
        }
    }

    func includes(_ note: Note) -> Bool {
        switch self {
        case .unused: !note.isUsed
        case .used: note.isUsed
        case .all: true
        }
    }
}

/// The GM's ideas, with a place to add one always at the top.
struct BankView: View {
    let campaign: Campaign

    @Environment(\.isBankOnly) private var isBankOnly
    @State private var filter = BankFilter.unused
    @State private var tagID: UUID?
    @State private var searchText = ""
    @State private var isShowingArchived = false
    @State private var notice: Notice?

    var body: some View {
        let tag = campaign.sortedTags.first { $0.id == tagID }
        let kept = (campaign.notes ?? []).filter { isShowingArchived || !$0.isArchived }
        let notes = kept.filter { filter.includes($0) && matches($0, tag: tag) }.newestFirst
        Form {
            Section { CaptureBox(campaign: campaign) { _ in showNewNotes() } }
            if !kept.isEmpty {
                Section {
                    Picker("Show", selection: $filter) {
                        ForEach(BankFilter.allCases) { option in
                            Text("\(option.name) \(kept.count(where: option.includes))").tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    if let tag {
                        LabeledContent {
                            Button("Show All Tags") { tagID = nil }.buttonStyle(.borderless)
                        } label: {
                            TagNames(tags: [tag])
                        }
                    }
                    ForEach(notes) { NoteRow(note: $0, campaign: campaign, notice: $notice) }
                    if notes.isEmpty { emptyRow(isFiltered: !searchText.isEmpty || tag != nil) }
                }
            } else if campaign.notes?.isEmpty == false {
                AllArchivedHint { isShowingArchived = true }.listRowBackground(Color.clear)
            } else {
                EmptyHint(icon: "tray", title: "Your bank is empty", message: isBankOnly
                    ? "Write ideas down as they come. On your iPad or Mac, you can turn them into events, threads, tracks and handouts."
                    : "Write ideas down as they come. Later, turn them into events, threads, tracks and handouts. Only you can see them here.")
                    .listRowBackground(Color.clear)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(isBankOnly ? campaign.name : "Bank")
        .searchable(text: $searchText, prompt: "Search notes")
        .toolbar {
            ToolbarItem(placement: .secondaryAction) {
                Picker("Tag", systemImage: "tag", selection: $tagID) {
                    Text("All Tags").tag(UUID?.none)
                    ForEach(campaign.sortedTags) { Text($0.name).tag(Optional($0.id)) }
                }
                .pickerStyle(.menu)
            }
            ToolbarItem(placement: .secondaryAction) {
                Toggle("Show Archived", systemImage: "archivebox", isOn: $isShowingArchived)
            }
        }
        .notice($notice)
    }

    @ViewBuilder private func emptyRow(isFiltered: Bool) -> some View {
        if isFiltered {
            EmptyHint(icon: "magnifyingglass", title: "No notes match",
                      message: "Try another word, or look through all your notes.") {
                Button("Show All Notes") {
                    searchText = ""
                    tagID = nil
                    filter = .all
                }
            }
        } else if filter == .unused {
            let hasArchived = campaign.notes?.contains { $0.isArchived && !$0.isUsed } == true && !isShowingArchived
            EmptyHint(icon: "tray", title: hasArchived ? "Every note is used or archived" : "Every note has been used",
                      message: "Write down whatever comes to mind next, and it will wait here.")
        } else {
            EmptyHint(icon: "tray", title: "Nothing used yet",
                      message: "Notes move here once you make an event, thread, track or handout from them.")
        }
    }

    private func matches(_ note: Note, tag: Tag?) -> Bool {
        (tag.map { note.tags?.contains($0) == true } ?? true)
            && (searchText.isEmpty || note.text.localizedStandardContains(searchText))
    }

    /// New notes would be hidden by most filters.
    private func showNewNotes() {
        filter = .unused
        tagID = nil
        searchText = ""
        notice = nil
    }
}

private struct NoteRow: View {
    let note: Note
    let campaign: Campaign
    @Binding var notice: Notice?

    @Environment(Router.self) private var router
    @Environment(\.isBankOnly) private var isBankOnly

    var body: some View {
        HStack {
            Button {
                router.open(.note(note.id))
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    if note.hasImage { Thumbnail(data: note.imageData) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.displayName).lineLimit(2)
                        if !note.body.isEmpty {
                            Text(note.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                        if note.tags?.isEmpty == false { TagNames(tags: note.tags ?? []) }
                        if note.isUsed {
                            Text("Used: \(note.usesSummary)")
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    // Nothing follows the chevron on iPhone, so it goes to the edge.
                    if isBankOnly { Spacer(minLength: 0) }
                    if note.isArchived { ArchivedLabel() }
                    RowChevron().frame(maxHeight: .infinity)
                }
            }
            .buttonStyle(.row)
            if !isBankOnly { MakeMenu(note: note, campaign: campaign, notice: $notice) }
        }
        .recordMenu(for: note)
    }
}

// MARK: - Getting ideas in

/// A place to write or paste ideas. What is typed stays until it is added,
/// even if Quill closes. Tags and a picture stay while the campaign is open.
struct CaptureBox: View {
    let campaign: Campaign
    let startsTyping: Bool
    let onAdd: ([Note]) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router
    @AppStorage private var draft: String
    @FocusState private var isTyping: Bool
    @State private var split: NoteSplit?
    @State private var isSplitting = false
    @State private var source: PictureSource?
    @State private var status = PictureStatus.idle

    init(campaign: Campaign, startsTyping: Bool = false, onAdd: @escaping ([Note]) -> Void) {
        self.campaign = campaign
        self.startsTyping = startsTyping
        self.onAdd = onAdd
        _draft = AppStorage(wrappedValue: "", "draft.\(campaign.id)")
    }

    private var isEmpty: Bool { router.draftPicture == nil && draft.allSatisfy(\.isWhitespace) }

    private var tags: Binding<[Tag]> {
        Binding(get: { campaign.sortedTags.filter { router.draftTagIDs.contains($0.id) } },
                set: { router.draftTagIDs = Set($0.map(\.id)) })
    }

    var body: some View {
        IdeaEditor(text: $draft)
            .focused($isTyping)
            .onAppear { if startsTyping { isTyping = true } }
            .onChange(of: draft, initial: true) { split = NoteSplit.suggested(for: draft) }
        if let split {
            Button("Split into \(split.pieces(of: draft).count) Notes…", systemImage: "scissors") { isSplitting = true }
        }
        if let picture = router.draftPicture {
            HStack {
                Thumbnail(data: picture)
                Spacer()
                Button("Remove Picture", role: .destructive) { router.draftPicture = nil }.buttonStyle(.borderless)
            }
        }
        PictureStatusLabel(status: status)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                Group { extras }.fixedSize()
                Spacer()
                addButton
            }
            // For large text, or a lot of tags.
            VStack(alignment: .leading, spacing: 12) {
                extras
                addButton.frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .picturePicker(source: $source, status: $status) { router.draftPicture = $0 }
        .sheet(isPresented: $isSplitting) {
            if let split { SplitSheet(text: draft, start: split, onAdd: add) }
        }
    }

    @ViewBuilder private var extras: some View {
        TagMenu(tags: tags, campaign: campaign)
        Menu(router.draftPicture == nil ? "Add Picture" : "Change Picture") { PictureButtons(source: $source) }
            .menuStyle(.button)
            .buttonStyle(.borderless)
    }

    private var addButton: some View {
        Button("Add") { add([draft]) }
            .filledButton()
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(isEmpty)
            .help("Add to the bank (⌘Return)")
    }

    private func add(_ texts: [String]) {
        guard !isEmpty else { return }
        let notes = Bank.add(texts, picture: router.draftPicture, tags: tags.wrappedValue, to: campaign, context: modelContext)
        draft = ""
        router.draftPicture = nil
        router.draftTagIDs = []
        status = .idle
        onAdd(notes)
    }
}

/// A text field can't be used for this, because Return would end it.
private struct IdeaEditor: View {
    @Binding var text: String

    var body: some View {
        TextEditor(text: $text)
            .growsWithText(from: 64, to: 240)
            .scrollContentBackground(.hidden)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Write or paste an idea")
                        .foregroundStyle(.tertiary)
                        // Where the editor puts its first letter.
                        .padding(.leading, 5)
                        #if os(iOS)
                        .padding(.top, 8)
                        #endif
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Write or paste an idea")
    }
}

/// The same box over any other screen.
struct NewNoteSheet: View {
    let campaign: Campaign

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CaptureBox(campaign: campaign, startsTyping: true) { _ in dismiss() }
                } footer: {
                    Text("Only you can see your notes.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Note")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }.help("What you wrote is kept until you add it")
                }
            }
        }
        .sheetSize(width: 460, height: 260)
    }
}

/// Shows how a long text would be cut up before anything is added.
struct SplitSheet: View {
    let text: String
    let onAdd: ([String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var split: NoteSplit
    @State private var left: Set<Int> = []

    init(text: String, start: NoteSplit, onAdd: @escaping ([String]) -> Void) {
        self.text = text
        self.onAdd = onAdd
        _split = State(initialValue: start)
    }

    var body: some View {
        let pieces = Array(split.pieces(of: text).enumerated())
        let chosen = pieces.filter { !left.contains($0.offset) }.map(\.element)
        NavigationStack {
            Form {
                Picker("Start a new note at each", selection: $split) {
                    ForEach(NoteSplit.allCases) { Text($0.name).tag($0) }
                }
                .onChange(of: split) { left = [] }
                Section {
                    ForEach(pieces, id: \.offset) { index, piece in
                        let parts = Note.split(piece)
                        Toggle(isOn: Binding(get: { !left.contains(index) }, set: { isOn in
                            if isOn { left.remove(index) } else { left.insert(index) }
                        })) {
                            Text(parts.title).lineLimit(2)
                            if !parts.body.isEmpty { Text(parts.body).lineLimit(2) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Split into Notes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .sheetButtons(chosen.count == 1 ? "Add 1 Note" : "Add \(chosen.count) Notes", isDisabled: chosen.isEmpty) {
                dismiss()
                onAdd(chosen)
            }
        }
        .sheetSize(width: 460, height: 480)
    }
}

private extension NoteSplit {
    var name: String {
        switch self {
        case .headings: "Heading"
        case .blankLines: "Blank line"
        case .lines: "Line"
        }
    }
}
