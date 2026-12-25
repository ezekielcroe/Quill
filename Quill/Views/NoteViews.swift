import SwiftData
import SwiftUI

// MARK: - Detail

struct NoteDetailView: View {
    @Bindable var note: Note
    let campaign: Campaign

    @Environment(\.isBankOnly) private var isBankOnly
    @State private var selection: TextSelection?
    @State private var notice: Notice?

    var body: some View {
        Form {
            Section {
                TextEditor(text: Binding(get: { note.text }, set: { note.text = $0; note.touch() }), selection: $selection)
                    .font(.body)
                    .frame(minHeight: 200)
                    .accessibilityLabel("Text")
                TagField(item: note, campaign: campaign)
            } footer: {
                if !isBankOnly {
                    Text("Only you can see this. Select part of the text to make something from that part alone.")
                }
            }
            if !isBankOnly || note.isUsed { NoteUsesSection(note: note, campaign: campaign) }
            PictureSection(item: note, name: note.displayName)
        }
        .formStyle(.grouped)
        .navigationTitle(note.displayName)
        .toolbar {
            if !isBankOnly {
                ToolbarItem(placement: .primaryAction) {
                    MakeMenu(note: note, campaign: campaign, selectedText: selectedText, notice: $notice)
                }
            }
        }
        .notice($notice)
    }

    private var selectedText: String? {
        guard case .selection(let range) = selection?.indices, !range.isEmpty,
              range.upperBound <= note.text.endIndex else { return nil }
        return String(note.text[range])
    }
}

/// What was made from a note, or linked to it since.
private struct NoteUsesSection: View {
    let note: Note
    let campaign: Campaign

    @Environment(\.isBankOnly) private var isBankOnly
    @Environment(\.modelContext) private var modelContext
    @State private var isLinking = false

    var body: some View {
        Section("Used in") {
            ForEach(note.uses, id: \.id) { item in
                if isBankOnly {
                    Label(item.name, systemImage: Destination.record(item).systemImage)
                } else {
                    LinkedRecordRow(item: item, campaign: campaign, showsIcon: true)
                }
            }
            if !isBankOnly {
                Button("Link to a Thread or Event", systemImage: "link") { isLinking = true }
                    .sheet(isPresented: $isLinking) {
                        LinkChecklist(title: "Link Note",
                                      groups: [LinkGroup(title: "Threads", records: campaign.allThreads.inOrder),
                                               LinkGroup(title: "Events", records: campaign.allEvents.inOrder)],
                                      linkedIDs: Set(note.uses.map(\.id)), toggle: toggleLink)
                    }
            }
        }
    }

    private func toggleLink(to id: UUID) {
        let candidates: [any Shareable] = campaign.allThreads + campaign.allEvents
        guard let item = candidates.first(where: { $0.id == id }) else { return }
        modelContext.performUndoable("Change Links") { item.toggleLink(to: note) }
    }
}

// MARK: - Making something

/// Turns a note, or the part that is selected, into something the table can
/// follow.
struct MakeMenu: View {
    let note: Note
    let campaign: Campaign
    var selectedText: String?
    @Binding var notice: Notice?

    @Environment(\.modelContext) private var modelContext
    @State private var newTrack: Excerpt?
    @State private var sharing: Excerpt?

    private var excerpt: Excerpt { Excerpt(of: note, selection: selectedText) }

    var body: some View {
        Menu(selectedText == nil ? "Make" : "Make from Selection") {
            Button("Event", systemImage: Destination.calendar.systemImage) { make(.event) }
            Button("Thread", systemImage: Destination.threads.systemImage) { make(.thread) }
            Button("Track…", systemImage: "circle.dotted.circle") { newTrack = excerpt }
            Button("Handout", systemImage: Destination.handouts.systemImage) { make(.handout) }
            Divider()
            Button("Share with Players…", systemImage: "person.3") { sharing = excerpt }
        }
        .menuStyle(.button)
        .fixedSize()
        .sheet(item: $newTrack) { excerpt in
            NewTrackSheet(campaign: campaign, excerpt: excerpt) { say("Made the track", $0) }
        }
        .sheet(item: $sharing) { excerpt in
            ShareNoteSheet(excerpt: excerpt, campaign: campaign) { notice = .shared($0, in: campaign) }
        }
    }

    private func make(_ product: Bank.Product) {
        let item = Bank.make(product, from: excerpt, in: campaign, context: modelContext)
        say("Made the \(product.name.lowercased())", item)
    }

    private func say(_ what: String, _ item: any Shareable) {
        notice = Notice(text: "\(what) “\(item.name)”", destination: .record(item))
    }
}

/// Shares the note, or the part of it, that is already chosen.
struct ShareNoteSheet: View {
    let excerpt: Excerpt
    let campaign: Campaign
    let onShare: (any Shareable) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ShareNoteForm(excerpt: excerpt, campaign: campaign) {
                dismiss()
                onShare($0)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
    }
}

/// Finds a note in the bank, then shares it.
struct ShareFromBankSheet: View {
    let campaign: Campaign
    let onShare: (any Shareable) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        let kept = (campaign.notes ?? []).filter { !$0.isArchived }.newestFirst
        let notes = kept.filter { searchText.isEmpty || $0.text.localizedStandardContains(searchText) }
        NavigationStack {
            List(notes) { note in
                NavigationLink {
                    ShareNoteForm(excerpt: Excerpt(of: note), campaign: campaign) {
                        dismiss()
                        onShare($0)
                    }
                } label: {
                    HStack(spacing: 12) {
                        if note.hasImage { Thumbnail(data: note.imageData) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.displayName).lineLimit(2)
                            if !note.body.isEmpty {
                                Text(note.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                }
            }
            .overlay {
                if kept.isEmpty {
                    EmptyHint(icon: "tray", title: "Your bank is empty",
                              message: "Write an idea down with New Note, and it will be here to share.")
                } else if notes.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
            }
            .searchable(text: $searchText, prompt: "Search notes")
            .navigationTitle("Share from the Bank")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 480)
        #endif
    }
}

/// Shows exactly what players will read, and asks who they are.
private struct ShareNoteForm: View {
    @State var excerpt: Excerpt
    let campaign: Campaign
    let onShare: (any Shareable) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var audience = Audience.gmOnly

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $excerpt.name).font(.title3.weight(.semibold))
                TextEditor(text: $excerpt.text)
                    .font(.body)
                    .frame(minHeight: 120)
                    .accessibilityLabel("Text")
            } header: {
                Text("What players will read")
            } footer: {
                Text("Change anything you like. Your note stays as it is.")
            }
            if excerpt.note.hasImage {
                Section {
                    Toggle("Include the picture", isOn: $excerpt.includesPicture)
                    if excerpt.includesPicture, let data = excerpt.note.imageData,
                       let image = Image(imageData: data, label: excerpt.name) {
                        image.resizable().scaledToFit().frame(maxHeight: 200)
                    }
                }
            }
            Section("Show it to") {
                Toggle("Party", isOn: Binding(get: { audience.kind == .party },
                                              set: { audience = $0 ? .party : .gmOnly }))
                PlayerToggles(audience: $audience, campaign: campaign)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Share Note")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Share") { onShare(Bank.share(excerpt, with: audience, in: campaign, context: modelContext)) }
                    .disabled(audience.kind == .gmOnly || excerpt.name.allSatisfy(\.isWhitespace))
            }
        }
    }
}
