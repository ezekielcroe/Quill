import SwiftData
import SwiftUI

// MARK: - List

struct HandoutListView: View {
    let campaign: Campaign

    @State private var isShowingArchived = false

    var body: some View {
        let handouts = campaign.allHandouts
            .filter { isShowingArchived || !$0.isArchived }
            .sorted { $0.modifiedAt > $1.modifiedAt }
        let roster = campaign.roster
        CardPage { fold in
            HandoutGroup(title: "Not shared yet", handouts: handouts.filter { $0.audience.reachesNobody(in: roster) }, campaign: campaign, fold: fold)
            HandoutGroup(title: "Shared", handouts: handouts.filter { !$0.audience.reachesNobody(in: roster) }, campaign: campaign, fold: fold)
        }
        .navigationTitle("Handouts")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { NewHandoutButton(owner: nil, campaign: campaign) }
            ShowArchivedItem(isOn: $isShowingArchived)
        }
        .overlay {
            if handouts.isEmpty, !campaign.allHandouts.isEmpty {
                AllArchivedHint { isShowingArchived = true }
            } else if handouts.isEmpty {
                EmptyHint(icon: "doc.text.image", title: "No handouts yet",
                          message: "Make letters, clues and maps ahead of time, then share them when the moment comes.") {
                    NewHandoutButton(owner: nil, campaign: campaign, title: "Add Handout").labelStyle(.titleOnly).filledButton()
                }
            }
        }
    }
}

private struct HandoutGroup: View {
    let title: String
    let handouts: [Handout]
    let campaign: Campaign
    let fold: Fold?

    @ScaledMetric private var narrowestCard: CGFloat = 164

    var body: some View {
        if !handouts.isEmpty {
            CardGroup(title: title, narrowest: narrowestCard, fold: fold) {
                ForEach(handouts) { HandoutCard(handout: $0, campaign: campaign) }
            }
        }
    }
}

/// A handout as the piece of paper it is, with the start of what it says.
private struct HandoutCard: View {
    let handout: Handout
    let campaign: Campaign

    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { router.open(.handout(handout.id)) } label: {
                VStack(alignment: .leading, spacing: 0) {
                    if handout.hasImage { Thumbnail(data: handout.imageData, size: CGSize(width: 320, height: 128), isBanner: true) }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(handout.name)
                            .font(.story(.title3, weight: .semibold))
                            // Clear of the turned corner.
                            .padding(.trailing, handout.hasImage ? 0 : 16)
                        if !handout.text.isEmpty {
                            Text(handout.text)
                                .font(.story(.subheadline))
                                .foregroundStyle(.secondary)
                                .lineLimit(handout.hasImage ? 2 : 5)
                        }
                        if let owner = handout.owner {
                            Label(owner.name, systemImage: owner.systemImage).font(.subheadline).foregroundStyle(.secondary)
                        }
                        TagNames(tags: handout.tags)
                        if handout.isArchived { ArchivedLabel() }
                    }
                    .multilineTextAlignment(.leading)
                    .padding([.horizontal, .top], 16)
                }
            }
            .buttonStyle(.row)
            ShareMenu(item: handout, campaign: campaign)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
        }
        .modifier(Paper(tint: handout.tint(in: campaign)))
        .recordMenu(for: handout)
    }
}

private extension Handout.Owner {
    var systemImage: String {
        switch self {
        case .thread: Destination.threads.systemImage
        case .event: Destination.calendar.systemImage
        }
    }
}

struct HandoutRow: View {
    let handout: Handout
    let campaign: Campaign

    var body: some View {
        HStack {
            RowLink(to: .handout(handout.id)) {
                HandoutLabel(handout: handout, campaign: campaign, showsOwner: false)
            }
            ShareMenu(item: handout, campaign: campaign)
        }
        .recordMenu(for: handout)
    }
}

struct HandoutLabel: View {
    let handout: Handout
    let campaign: Campaign
    let showsOwner: Bool

    var body: some View {
        HStack(spacing: 12) {
            if handout.hasImage {
                Thumbnail(data: handout.imageData, size: CGSize(width: 28, height: 36))
            } else {
                PaperIcon(tint: handout.tint(in: campaign))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(handout.name).font(.story(.body))
                if showsOwner, let owner = handout.owner {
                    Text(owner.name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                TagNames(tags: handout.tags)
            }
            if handout.isArchived { ArchivedLabel() }
        }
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
    var title = "New Handout"

    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var modelContext
    @State private var isNaming = false

    var body: some View {
        Button(title, systemImage: "plus") { isNaming = true }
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
        RecordPage {
            Section {
                RecordHeader(record: handout, campaign: campaign)
                LabeledContent("Belongs to") {
                    Button(handout.owner?.name ?? "Nothing") { isAttaching = true }.buttonStyle(.borderless)
                }
            }
            RecordTextSection(record: handout)
        } links: {
            PictureSection(item: handout, name: handout.name)
            NotesSection(item: handout, campaign: campaign)
        }
        .navigationTitle(handout.name)
        .sheet(isPresented: $isAttaching) {
            AttachHandoutSheet(handout: handout, campaign: campaign)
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
                OwnerSection(title: "Threads", owners: matches(campaign.allThreads.inOrder).map(Handout.Owner.thread), onSelect: attach)
                OwnerSection(title: "Events", owners: matches(campaign.allEvents.inOrder).map(Handout.Owner.event), onSelect: attach)
            }
            .overlay {
                if campaign.allThreads.isEmpty && campaign.allEvents.isEmpty {
                    EmptyHint(icon: "link", title: "Nothing to attach it to yet",
                              message: "Add a thread or an event first. A handout can also stay on its own.")
                }
            }
            .searchable(text: $searchText)
            .navigationTitle("Attach Handout")
            .cancelButton()
        }
        .sheetSize(width: 380, height: 400)
    }

    private func matches<Item: Shareable>(_ items: [Item]) -> [Item] {
        items.filter { !$0.isArchived && (searchText.isEmpty || $0.name.localizedStandardContains(searchText)) }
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
