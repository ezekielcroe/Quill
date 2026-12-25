import SwiftUI

/// Finds events, threads, tracks and handouts by name, and notes by anything
/// in them. What is archived is listed after the rest.
struct FindView: View {
    let campaign: Campaign
    let onSelect: (Destination) -> Void

    @State private var query = ""
    @State private var isSearching = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let matches = campaign.matches(for: query)
        let archived = matches.filter(\.isArchived)
        NavigationStack {
            List {
                ForEach(matches.filter { !$0.isArchived }, content: row)
                if !archived.isEmpty {
                    Section("Archived") { ForEach(archived, content: row) }
                }
            }
            .overlay {
                if matches.isEmpty && query.isEmpty {
                    EmptyHint(icon: "magnifyingglass", title: "Nothing to find yet",
                              message: "Notes, events, threads, tracks and handouts are listed here once you add them.")
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, isPresented: $isSearching, prompt: "Search this campaign")
            .navigationTitle("Find")
            .cancelButton()
        }
        .sheetSize(width: 420, height: 360)
    }

    private func row(_ match: Match) -> some View {
        Button {
            onSelect(match.destination)
            dismiss()
        } label: {
            LabeledContent {
                Text(match.destination.label)
            } label: {
                Label(match.name, systemImage: match.destination.systemImage)
            }
        }
        .buttonStyle(.row)
    }
}

/// Something in the campaign that fits what the GM is looking for.
struct Match: Identifiable {
    let name: String
    let destination: Destination
    let isArchived: Bool
    var id: Destination { destination }
}

extension Campaign {
    /// The first 50 matches in order of name, with archived ones last.
    func matches(for query: String) -> [Match] {
        let query = query.trimmed
        func isMatch(_ text: String) -> Bool { query.isEmpty || text.localizedStandardContains(query) }
        let records: [any Shareable] = allEvents + allThreads + allTracks + allHandouts
        let found = records.filter { isMatch($0.name) }
            .map { Match(name: $0.name, destination: .record($0), isArchived: $0.isArchived) }
        let notes = (notes ?? []).filter { isMatch($0.text) }
            .map { Match(name: $0.displayName, destination: .note($0.id), isArchived: $0.isArchived) }
        return Array((found + notes)
            .sorted { $0.isArchived == $1.isArchived ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $1.isArchived }
            .prefix(50))
    }
}
