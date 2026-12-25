import SwiftUI

/// Finds events, threads, tracks and handouts by name.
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
                              message: "Events, threads, tracks and handouts are listed here once you add them.")
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .searchable(text: $query, isPresented: $isSearching, prompt: "Events, threads, tracks and handouts")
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
        func found(_ records: [any Shareable], _ destination: (UUID) -> Destination) -> [Match] {
            records
                .filter { !$0.isArchived && (query.isEmpty || $0.name.localizedStandardContains(query)) }
                .map { Match(name: $0.name, destination: destination($0.id)) }
        }
        let all = found(campaign.allEvents, Destination.event) + found(campaign.allThreads, Destination.thread)
            + found(campaign.allTracks, Destination.track) + found(campaign.allHandouts, Destination.handout)
        return Array(all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.prefix(50))
    }
}
