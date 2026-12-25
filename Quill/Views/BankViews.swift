import SwiftData
import SwiftUI

extension EnvironmentValues {
    /// On an iPhone, Quill holds the bank and nothing else.
    @Entry var isBankOnly = false
    /// An iPhone Duo, which has more to it than the bank once it is open.
    @Entry var hasHinge = false
}

// MARK: - List

private enum BankFilter: CaseIterable, Identifiable {
    case unused, used, all

    var id: Self { self }

    var name: String {
        switch self {
        case .unused: "Unused"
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
    @Environment(\.hasHinge) private var hasHinge
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(TableHost.self) private var host
    @State private var filter = BankFilter.unused
    @State private var tagID: UUID?
    @State private var searchText = ""
    @State private var isShowingArchived = false
    @State private var notice: Notice?
    @State private var fold: Fold?

    var body: some View {
        Group {
            if isBankOnly { oneList } else { facingPages }
        }
        .background(.page)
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
            ShowArchivedItem(isOn: $isShowingArchived)
        }
        .notice($notice)
    }

    // MARK: Layout

    /// A phone has room for one list of everything.
    private var oneList: some View {
        PageForm {
            Section {
                CaptureBox(campaign: campaign, onAdd: showNewNotes)
            } footer: {
                // Closing an iPhone Duo leaves the players' pages running.
                if host.campaign != nil {
                    Label("You're still hosting. Open your iPhone to run the table.", systemImage: "antenna.radiowaves.left.and.right")
                        .foregroundStyle(Color.seen)
                }
            }
            notes
        }
    }

    /// Writing on one side, and what is already written on the other.
    private var facingPages: some View {
        GeometryReader { page in
            let panes = TwoPanes(narrowest: 320, share: 0.42, fold: fold)
            let isFacing = panes.isSideBySide(in: page.size)
            panes {
                PageForm {
                    Section {
                        CaptureBox(campaign: campaign, height: writingHeight(isFacing: isFacing), onAdd: showNewNotes)
                    } footer: {
                        if isFacing { Text("Only you can see your notes.") }
                    }
                }
                PageForm { notes }
            }
        }
        .readFold($fold)
    }

    /// Leaves room for the buttons below the writing.
    private func writingHeight(isFacing: Bool) -> CGFloat {
        if isFacing { return textSize.isAccessibilitySize ? 120 : 240 }
        return fold == nil ? 64 : 140
    }

    // MARK: Notes

    @ViewBuilder private var notes: some View {
        let tag = campaign.sortedTags.first { $0.id == tagID }
        let kept = (campaign.notes ?? []).filter { isShowingArchived || !$0.isArchived }
        let shown = kept.filter { filter.includes($0) && matches($0, tag: tag) }.newestFirst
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
                ForEach(shown) { NoteRow(note: $0, campaign: campaign, notice: $notice) }
                if shown.isEmpty { emptyRow(isFiltered: !searchText.isEmpty || tag != nil) }
            }
        } else if campaign.notes?.isEmpty == false {
            AllArchivedHint { isShowingArchived = true }.listRowBackground(Color.clear)
        } else {
            EmptyHint(icon: "tray", title: "Your bank is empty", message: "Write ideas down as they come. \(whatNotesBecome)")
                .listRowBackground(Color.clear)
        }
    }

    private var whatNotesBecome: String {
        guard isBankOnly else { return "Later, turn them into events, threads, tracks and handouts. Only you can see them here." }
        return "\(hasHinge ? "Open your iPhone and" : "On your iPad or Mac,") you can turn them into events, threads, tracks and handouts."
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

    @Environment(\.isBankOnly) private var isBankOnly

    var body: some View {
        HStack {
            RowLink(to: .note(note.id)) {
                NoteLabel(note: note, showsDetails: true)
                // Nothing follows the arrow on iPhone, so it goes to the edge.
                if isBankOnly { Spacer(minLength: 0) }
                if note.isArchived { ArchivedLabel() }
            }
            if !isBankOnly { MakeMenu(note: note, campaign: campaign, notice: $notice).labelStyle(.titleOnly).buttonStyle(.borderless) }
        }
        .recordMenu(for: note)
    }
}

/// The start of a note and its picture, wherever notes are listed.
struct NoteLabel: View {
    let note: Note
    /// Its tags, and what was made from it.
    var showsDetails = false

    var body: some View {
        HStack(spacing: 12) {
            if note.hasImage { Thumbnail(data: note.imageData) }
            VStack(alignment: .leading, spacing: 2) {
                Text(note.displayName).font(.story(.body)).lineLimit(2)
                if !note.body.isEmpty {
                    Text(note.body).font(.story(.subheadline)).foregroundStyle(.secondary).lineLimit(2)
                }
                if showsDetails {
                    TagNames(tags: note.tags)
                    if note.isUsed {
                        Text("Used: \(note.usesSummary)").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}
