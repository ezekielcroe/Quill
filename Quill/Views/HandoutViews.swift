import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - List

struct HandoutListView: View {
    let campaign: Campaign

    @State private var isShowingArchived = false

    var body: some View {
        let handouts = campaign.allHandouts
            .filter { isShowingArchived || !$0.isArchived }
            .sorted { $0.modifiedAt > $1.modifiedAt }
        Form {
            HandoutListSection(title: "Not shared yet", handouts: handouts.filter { $0.audience.kind == .gmOnly }, campaign: campaign)
            HandoutListSection(title: "Shared", handouts: handouts.filter { $0.audience.kind != .gmOnly }, campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle("Handouts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { NewHandoutButton(owner: nil, campaign: campaign) }
            ToolbarItem(placement: .secondaryAction) {
                Toggle("Show Archived", systemImage: "archivebox", isOn: $isShowingArchived)
            }
        }
        .overlay {
            if handouts.isEmpty {
                EmptyHint(icon: "doc.text.image", title: "No handouts yet",
                          message: "Make letters, clues and maps ahead of time, then share them when the moment comes.") {
                    NewHandoutButton(owner: nil, campaign: campaign)
                }
            }
        }
    }
}

private struct HandoutListSection: View {
    let title: String
    let handouts: [Handout]
    let campaign: Campaign

    var body: some View {
        if !handouts.isEmpty {
            Section(title) {
                ForEach(handouts) { HandoutRow(handout: $0, campaign: campaign, showsOwner: true) }
            }
        }
    }
}

struct HandoutRow: View {
    let handout: Handout
    let campaign: Campaign
    var showsOwner = false

    @Environment(Router.self) private var router

    var body: some View {
        HStack {
            Button {
                router.open(.handout(handout.id))
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: handout.hasImage ? "photo" : "doc.text")
                        .foregroundStyle(.secondary)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(handout.name)
                        if showsOwner, let owner = handout.owner {
                            Text(owner.name).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if handout.tags?.isEmpty == false { TagNames(tags: handout.tags ?? []) }
                    }
                    if handout.isArchived { Text("Archived").font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            .buttonStyle(.row)
            ShareMenu(item: handout, campaign: campaign)
        }
        .recordMenu(for: handout)
    }
}

/// The handouts attached to one thread or event.
struct HandoutsSection: View {
    let handouts: [Handout]?
    let owner: Handout.Owner
    let campaign: Campaign

    var body: some View {
        let attached = (handouts ?? []).filter { !$0.isArchived }.sorted { $0.createdAt < $1.createdAt }
        Section("Handouts") {
            ForEach(attached) { HandoutRow(handout: $0, campaign: campaign) }
            NewHandoutButton(owner: owner, campaign: campaign)
        }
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
                NameSheet(title: "New Handout") { name in
                    let handout = Handout(name: name)
                    modelContext.performUndoable("Add Handout") {
                        modelContext.insert(handout)
                        handout.campaign = campaign
                        handout.owner = owner
                    }
                    router.open(.handout(handout.id))
                }
            }
    }
}

// MARK: - Detail

struct HandoutDetailView: View {
    let handout: Handout
    let campaign: Campaign

    @State private var isAttaching = false

    var body: some View {
        Form {
            Section {
                RecordHeader(record: handout, campaign: campaign)
                LabeledContent("Belongs to") {
                    Button(handout.owner?.name ?? "Nothing") { isAttaching = true }.buttonStyle(.borderless)
                }
            }
            RecordTextSection(record: handout)
            HandoutImageSection(handout: handout)
        }
        .formStyle(.grouped)
        .navigationTitle(handout.name)
        .sheet(isPresented: $isAttaching) {
            AttachHandoutSheet(handout: handout, campaign: campaign)
        }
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
        Section("Picture") {
            if let data = handout.imageData, let image = Image(imageData: data, label: handout.name) {
                image.resizable().scaledToFit().frame(maxHeight: 320)
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle")
            }
            Button("Choose File", systemImage: "folder") { isChoosingFile = true }
            if handout.hasImage {
                Button("Remove Picture", systemImage: "trash", role: .destructive) { setImage(nil) }
            }
            if isLoading { ProgressView("Preparing picture…") }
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
            errorMessage = "That picture couldn't be opened. Try a JPEG, PNG or HEIC file."
            return
        }
        setImage(jpeg)
    }

    private func setImage(_ data: Data?) {
        modelContext.performUndoable(data == nil ? "Remove Picture" : "Add Picture") {
            handout.setImage(data)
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
                if let owner = handout.owner {
                    Button("Detach from \(owner.name)", role: .destructive) { attach(nil) }
                }
                OwnerSection(title: "Threads", owners: matches(campaign.allThreads).map(Handout.Owner.thread), onSelect: attach)
                OwnerSection(title: "Events", owners: matches(campaign.allEvents).map(Handout.Owner.event), onSelect: attach)
            }
            .overlay {
                if campaign.allThreads.isEmpty && campaign.allEvents.isEmpty {
                    EmptyHint(icon: "link", title: "Nothing to attach it to yet",
                              message: "Add a thread or an event first. A handout can also stay on its own.")
                }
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

    private func matches<Item: Shareable>(_ items: [Item]) -> [Item] {
        items
            .filter { !$0.isArchived && (searchText.isEmpty || $0.name.localizedStandardContains(searchText)) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func attach(_ owner: Handout.Owner?) {
        modelContext.performUndoable(owner == nil ? "Detach Handout" : "Attach Handout") {
            handout.owner = owner
            handout.touch()
        }
        dismiss()
    }
}

private struct OwnerSection: View {
    let title: String
    let owners: [Handout.Owner]
    let onSelect: (Handout.Owner) -> Void

    var body: some View {
        if !owners.isEmpty {
            Section(title) {
                ForEach(owners) { owner in
                    Button(owner.name) { onSelect(owner) }.buttonStyle(.row)
                }
            }
        }
    }
}
