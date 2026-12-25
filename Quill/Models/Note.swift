import Foundation
import SwiftData

/// An idea in the GM's bank. Notes can't be shared. To show one to players,
/// the GM makes something from it.
@Model
final class Note: Archivable, Taggable, Pictured {
    var id: UUID = UUID()
    var text: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()

    @Attribute(.externalStorage)
    var imageData: Data?
    var imageWidth: Int = 0
    var imageHeight: Int = 0

    var campaign: Campaign?
    var tags: [Tag]?

    // What came of this note, or what the GM attached it to.
    @Relationship(inverse: \CalendarEvent.notes)
    var events: [CalendarEvent]?
    @Relationship(inverse: \StoryThread.notes)
    var threads: [StoryThread]?
    @Relationship(inverse: \Track.notes)
    var tracks: [Track]?
    @Relationship(inverse: \Handout.notes)
    var handouts: [Handout]?

    /// The first line that has something on it.
    var title: String { Self.split(text).title }

    /// Everything after the title.
    var body: String { Self.split(text).body }

    /// The title, or what to call a note that has none.
    var displayName: String {
        title.isEmpty ? (hasImage ? "Picture" : "Empty note") : title
    }

    /// Everything made from this note or linked to it.
    var uses: [any Shareable] {
        (events ?? []) + (threads ?? []) + (tracks ?? []) + (handouts ?? [])
    }

    var isUsed: Bool { !uses.isEmpty }

    /// "1 event, 2 handouts"
    var usesSummary: String {
        [("event", events?.count), ("thread", threads?.count), ("track", tracks?.count), ("handout", handouts?.count)]
            .compactMap { kind, amount in
                guard let amount, amount > 0 else { return nil }
                return "\(amount) \(kind)\(amount == 1 ? "" : "s")"
            }
            .joined(separator: ", ")
    }

    func touch() { modifiedAt = .now }

    static func split(_ text: String) -> (title: String, body: String) {
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(maxSplits: 1, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        return (lines.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "",
                lines.count > 1 ? lines[1].trimmingCharacters(in: .whitespacesAndNewlines) : "")
    }

    init(text: String = "") {
        self.id = UUID()
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension [Note] {
    var newestFirst: [Note] { sorted { $0.createdAt > $1.createdAt } }
}
