import Foundation
import SwiftData

/// What the GM can do with the ideas in the bank. Each change is a single
/// undo step.
enum Bank {
    /// What a note can become at once. A track has choices to make first, so
    /// `NewTrackSheet` makes those.
    enum Product: String, CaseIterable, Identifiable {
        case event, thread, handout
        var id: Self { self }
        var name: String { rawValue.capitalized }
    }

    /// Adds notes that will be listed in the order given. Blank texts are
    /// left out, unless there is a picture to go with the first.
    @discardableResult
    static func add(_ texts: [String], picture: Data? = nil, tags: [Tag] = [],
                    to campaign: Campaign, context: ModelContext) -> [Note] {
        let kept = texts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let contents = kept.isEmpty && picture != nil ? [""] : kept
        guard !contents.isEmpty else { return [] }

        return context.performUndoable(contents.count == 1 ? "Add Note" : "Add Notes") {
            let now = Date()
            let notes = contents.enumerated().map { index, text in
                let note = Note(text: text)
                // The bank lists the newest first.
                note.createdAt = now.addingTimeInterval(-Double(index) / 1000)
                context.insert(note)
                note.campaign = campaign
                if !tags.isEmpty { note.tags = tags }
                return note
            }
            if let picture { notes[0].setImage(picture) }
            return notes
        }
    }

    /// Makes something from a note. It starts as GM only, with a copy of the
    /// text, so trimming it leaves the note as it was.
    @discardableResult
    static func make(_ product: Product, from excerpt: Excerpt,
                     in campaign: Campaign, context: ModelContext) -> any Shareable {
        context.performUndoable("Make \(product.name)") {
            let item: any Shareable & PersistentModel = switch product {
            case .event: CalendarEvent(name: excerpt.name)
            case .thread: StoryThread(name: excerpt.name)
            case .handout: Handout(name: excerpt.name)
            }
            context.insert(item)
            item.campaign = campaign
            fill(item, from: excerpt)
            return item
        }
    }

    /// Copies what the note holds, and links the two.
    static func fill(_ item: any Shareable, from excerpt: Excerpt) {
        item.text = excerpt.text
        item.notes = [excerpt.note]
        if let tags = excerpt.note.tags, !tags.isEmpty { (item as? any Taggable)?.tags = tags }
        if excerpt.includesPicture { (item as? any Pictured)?.setImage(excerpt.note.imageData) }
    }

    /// Makes a handout from a note and shows it to players in one go.
    @discardableResult
    static func share(_ excerpt: Excerpt, with audience: Audience,
                      in campaign: Campaign, context: ModelContext) -> any Shareable {
        context.performUndoable("Share Note") {
            let handout = make(.handout, from: excerpt, in: campaign, context: context)
            ShareService.setAudience(audience, for: handout, in: campaign, context: context)
            return handout
        }
    }
}

/// The part of a note being used: all of it, or the text that is selected.
struct Excerpt: Identifiable {
    let note: Note
    var name: String
    var text: String
    /// A selection leaves the picture behind.
    var includesPicture: Bool

    var id: UUID { note.id }

    init(of note: Note, selection: String? = nil) {
        let selected = selection.flatMap { $0.contains { !$0.isWhitespace } ? $0 : nil }
        let source = (selected ?? note.text).trimmingCharacters(in: .whitespacesAndNewlines)
        let split = Note.split(source)
        self.note = note
        includesPicture = selected == nil && note.hasImage
        if split.title.count > Self.longestName {
            // Too long for a name, so the text keeps all of it.
            name = Self.shortened(split.title)
            text = source
        } else {
            name = split.title.isEmpty ? "Picture" : split.title
            text = split.body
        }
    }

    private static let longestName = 80

    private static func shortened(_ line: String) -> String {
        let start = line.prefix(60)
        let words = start.lastIndex(where: \.isWhitespace).map { start[..<$0] } ?? start
        return words.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters)) + "…"
    }
}
