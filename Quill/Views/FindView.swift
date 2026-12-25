import SwiftUI

/// Finds events, threads, tracks and handouts by name, and notes by anything
/// in them.
struct FindView: View {
    let campaign: Campaign
    let onSelect: (Destination) -> Void

    @State private var query = ""
    @State private var isSearching = true
    @Environment(\.dismiss) private var dismiss

    private struct Match: Identifiable {
        let name: String
        let destination: Destination
        var id: Destination { destination }
    }

    var body: some View {
        let matches = matches
        NavigationStack {
            List(matches) { match in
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
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #endif
    }

    private var matches: [Match] {
        func isMatch(_ text: String) -> Bool { query.isEmpty || text.localizedStandardContains(query) }
        let records: [any Shareable] = campaign.allEvents + campaign.allThreads + campaign.allTracks + campaign.allHandouts
        let found = records.filter { !$0.isArchived && isMatch($0.name) }
            .map { Match(name: $0.name, destination: .record($0)) }
        let notes = (campaign.notes ?? []).filter { !$0.isArchived && isMatch($0.text) }
            .map { Match(name: $0.displayName, destination: .note($0.id)) }
        return Array((found + notes).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.prefix(50))
    }
}
