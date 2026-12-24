import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - List

struct HandoutListView: View {
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var showArchived = false

    var body: some View {
        List {
            section("Not Shared Yet", handouts.filter { $0.audience.kind == .gmOnly })
            section("Shared", handouts.filter { $0.audience.kind != .gmOnly })
        }
        .navigationTitle("Handouts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NewHandoutButton(owner: nil, campaign: campaign)
            }
            ToolbarItem {
                Toggle("Archived", systemImage: "archivebox", isOn: $showArchived)
            }
        }
        .overlay {
            if handouts.isEmpty {
                EmptyHint(icon: "doc.text.image", title: "No handouts",
                          message: "Letters, clues and maps to show your players. Add one with the + button.")
            }
        }
    }

    private var handouts: [Handout] {
        campaign.allHandouts
            .filter { showArchived || !$0.isArchived }
            .sorted { $0.modifiedAt > $1.modifiedAt }
    }

    @ViewBuilder
    private func section(_ title: String, _ handouts: [Handout]) -> some View {
        if !handouts.isEmpty {
            Section(title) {
                ForEach(handouts, id: \.id) { HandoutRow(handout: $0, campaign: campaign, showsOwner: true) }
            }
        }
    }
}

struct HandoutRow: View {
    let handout: Handout
    let campaign: Campaign
    var showsOwner = false

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        HStack {
            Button {
                router.navigate(to: .handout(id: handout.id))
            } label: {
                HStack {
                    Image(systemName: handout.imageData == nil ? "doc.text" : "photo")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading) {
                        Text(handout.name)
                        if showsOwner, let owner = handout.owner {
                            Text(owner.name).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if handout.isArchived {
                        Image(systemName: "archivebox").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.row)
            ShareMenu(item: handout, campaign: campaign)
        }
        .archiveDeleteMenu(
            recordName: handout.name,
            cascadeNote: "Deletes the handout and its image. Players can no longer open it.",
            isArchived: handout.isArchived,
            onArchive: {
                modelContext.performUndoable(handout.isArchived ? "Unarchive Handout" : "Archive Handout") {
                    handout.isArchived.toggle()
                }
            },
            onDelete: {
                modelContext.performUndoable("Delete Handout") { modelContext.delete(handout) }
            }
        )
    }
}

/// The handouts attached to one entity, thread or event.
struct HandoutsSection: View {
    let handouts: [Handout]?
    let owner: Handout.Owner
    let campaign: Campaign

    var body: some View {
        Section("Handouts") {
            ForEach(attached, id: \.id) { HandoutRow(handout: $0, campaign: campaign) }
            NewHandoutButton(owner: owner, campaign: campaign)
        }
    }

    private var attached: [Handout] {
        (handouts ?? []).filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }
    }
}

struct NewHandoutButton: View {
    let owner: Handout.Owner?
    let campaign: Campaign

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var isNaming = false

    var body: some View {
        Button("New Handout", systemImage: "plus") { isNaming = true }
            .sheet(isPresented: $isNaming) {
                NamePromptSheet(title: "New Handout") { name in
                    let handout = Handout(name: name)
                    modelContext.performUndoable("Create Handout") {
                        modelContext.insert(handout)
                        handout.campaign = campaign
                        handout.owner = owner
                    }
                    router.navigate(to: .handout(id: handout.id))
                }
            }
    }
}

// MARK: - Detail

struct HandoutDetailView: View {
    @Bindable var handout: Handout
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var isAttaching = false

    var body: some View {
        Form {
            Section {
                TextField("Name", text: edited(\.name))
                    .font(.title3.bold())
                LabeledContent("Visibility") { ShareMenu(item: handout, campaign: campaign) }
                LabeledContent("Attached to") {
                    Button(handout.owner?.name ?? "Nothing") { isAttaching = true }
                }
            }
            Section("Text") {
                TextEditor(text: edited(\.text)).frame(minHeight: 120)
            }
            HandoutImageSection(handout: handout)
        }
        .formStyle(.grouped)
        .navigationTitle(handout.name)
        .sheet(isPresented: $isAttaching) {
            AttachHandoutSheet(handout: handout, campaign: campaign)
        }
        .onDisappear {
            if modelContext.hasChanges { try? modelContext.save() }
        }
    }

    private func edited(_ keyPath: ReferenceWritableKeyPath<Handout, String>) -> Binding<String> {
        Binding(get: { handout[keyPath: keyPath] },
                set: { handout[keyPath: keyPath] = $0; handout.touch() })
    }
}

struct HandoutImageSection: View {
    let handout: Handout

    @Environment(\.modelContext) private var modelContext
    @State private var photo: PhotosPickerItem?
    @State private var isChoosingFile = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Section("Image") {
            if let data = handout.imageData, let image = Image(imageData: data, label: handout.name) {
                image.resizable().scaledToFit().frame(maxHeight: 320)
                Button("Remove Image", systemImage: "trash", role: .destructive) { setImage(nil) }
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }
            Button("Choose File", systemImage: "folder") { isChoosingFile = true }
            if isLoading { ProgressView("Preparing image…") }
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            Task { await load { try readFile(at: url) } }
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            photo = nil
            Task { await load { try await item.loadTransferable(type: Data.self) } }
        }
    }

    private func readFile(at url: URL) throws -> Data {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    private func load(_ read: () async throws -> Data?) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        guard let original = try? await read(),
              let jpeg = await Task.detached(operation: { ImageImport.jpeg(from: original) }).value
        else {
            errorMessage = "That image couldn't be opened. Try a JPEG, PNG or HEIC file."
            return
        }
        setImage(jpeg)
    }

    private func setImage(_ data: Data?) {
        modelContext.performUndoable(data == nil ? "Remove Image" : "Add Image") {
            handout.imageData = data
            handout.touch()
        }
    }
}

// MARK: - Attach

struct AttachHandoutSheet: View {
    let handout: Handout
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    var body: some View {
        NavigationStack {
            List {
                if handout.owner != nil {
                    Button("Detach from \(handout.owner?.name ?? "")", role: .destructive) { attach(nil) }
                }
                section("Entities", campaign.allEntityInstances.filter { !$0.isArchived }.map(Handout.Owner.entity))
                section("Threads", campaign.allThreads.filter { !$0.isArchived }.map(Handout.Owner.thread))
                section("Events", campaign.allEvents.filter { !$0.isArchived }.map(Handout.Owner.event))
            }
            .searchable(text: $searchText)
            .navigationTitle("Attach Handout")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 400)
        #endif
    }

    @ViewBuilder
    private func section(_ title: String, _ owners: [Handout.Owner]) -> some View {
        let matches = owners
            .filter { searchText.isEmpty || $0.name.localizedCaseInsensitiveContains(searchText) }
            .sorted { $0.name < $1.name }
        if !matches.isEmpty {
            Section(title) {
                ForEach(matches, id: \.id) { owner in
                    Button(owner.name) { attach(owner) }
                }
            }
        }
    }

    private func attach(_ owner: Handout.Owner?) {
        modelContext.performUndoable(owner == nil ? "Detach Handout" : "Attach Handout") {
            handout.owner = owner
            handout.touch()
        }
        dismiss()
    }
}
