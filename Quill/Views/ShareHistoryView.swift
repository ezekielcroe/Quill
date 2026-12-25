import SwiftUI

/// Who was shown what, and when. Newest first.
struct ShareHistoryView: View {
    let campaign: Campaign

    var body: some View {
        let history = campaign.shareHistory
        PageForm {
            ForEach(history) { record in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.itemName).font(.story(.body))
                        Label(record.summary(in: campaign), systemImage: record.isTakenBack ? "eye.slash" : "eye")
                            .font(.subheadline).foregroundStyle(record.isTakenBack ? Color.secondary : Color.seen)
                    }
                    Spacer()
                    Text(record.date, format: .dateTime.day().month().hour().minute())
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("Sharing History")
        .overlay {
            if history.isEmpty {
                EmptyHint(icon: "clock.arrow.circlepath", title: "Nothing shared yet",
                          message: "Each time you share something or take it back, it is listed here.")
            }
        }
    }
}

extension ShareRecord {
    /// "Shared with Ana and Ben".
    func summary(in campaign: Campaign) -> String {
        let names = if audience.kind == .party {
            "the party"
        } else if audience.reachesNobody(in: campaign.roster) {
            "a removed player"
        } else {
            audience.names(in: campaign)
        }
        return isTakenBack ? "Taken back from \(names)" : "Shared with \(names)"
    }
}
