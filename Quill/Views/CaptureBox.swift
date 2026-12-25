import SwiftData
import SwiftUI

/// A place to write or paste ideas. What is typed stays until it is added,
/// even if Quill closes. Tags and a picture stay while the campaign is open.
struct CaptureBox: View {
    let campaign: Campaign
    let startsTyping: Bool
    /// Before anything is written.
    let height: CGFloat
    let onAdd: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(Router.self) private var router
    @AppStorage private var draft: String
    @FocusState private var isTyping: Bool
    @State private var split: NoteSplit?
    @State private var isSplitting = false
    @State private var source: PictureSource?
    @State private var status = PictureStatus.idle

    init(campaign: Campaign, startsTyping: Bool = false, height: CGFloat = 64, onAdd: @escaping () -> Void = {}) {
        self.campaign = campaign
        self.startsTyping = startsTyping
        self.height = height
        self.onAdd = onAdd
        _draft = AppStorage(wrappedValue: "", "draft.\(campaign.id)")
    }

    private var isEmpty: Bool { router.draftPicture == nil && draft.allSatisfy(\.isWhitespace) }

    private var tags: Binding<[Tag]> {
        Binding(get: { campaign.sortedTags.filter { router.draftTagIDs.contains($0.id) } },
                set: { router.draftTagIDs = Set($0.map(\.id)) })
    }

    var body: some View {
        IdeaEditor(text: $draft, height: height)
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
        Bank.add(texts, picture: router.draftPicture, tags: tags.wrappedValue, to: campaign, context: modelContext)
        draft = ""
        status = .idle
        router.finishDraft()
        onAdd()
    }
}

/// A text field can't be used for this, because Return would end it.
private struct IdeaEditor: View {
    @Binding var text: String
    let height: CGFloat

    var body: some View {
        TextEditor(text: $text)
            .growsWithText(from: height, to: max(height, 240))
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
            .font(.story(.body))
            .accessibilityLabel("Write or paste an idea")
    }
}

/// The same box over any other screen.
struct NewNoteSheet: View {
    let campaign: Campaign

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PageForm {
                Section {
                    CaptureBox(campaign: campaign, startsTyping: true)
                } footer: {
                    Text("Only you can see your notes.")
                }
            }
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
            PageForm {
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
