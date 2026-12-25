import SwiftUI

/// Who was shown what, and when. Newest first.
struct ShareHistoryView: View {
    let campaign: Campaign

    var body: some View {
        let history = campaign.shareHistory
        Form {
            ForEach(history) { record in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        Text(record.itemName)
                        Label(summary(of: record), systemImage: record.isTakenBack ? "eye.slash" : "eye")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(record.date, format: .dateTime.day().month().hour().minute())
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Sharing History")
        .overlay {
            if history.isEmpty {
                EmptyHint(icon: "clock.arrow.circlepath", title: "Nothing shared yet",
                          message: "Each time you share something or take it back, it is listed here.")
            }
        }
    }

    private func summary(of record: ShareRecord) -> String {
        let audience = record.audience
        let names = switch audience.names(in: campaign) {
        case "Party": "the party"
        case "Nobody": "a removed player"
        case let names: names
        }
        return record.isTakenBack ? "Taken back from \(names)" : "Shared with \(names)"
    }
}
