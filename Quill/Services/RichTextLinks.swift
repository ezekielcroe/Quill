import Foundation

// MARK: - Rich Text Entity Links

/// Inline entity links in note fields.
///
/// Token format:  [[entity:UUID]]  or  [[entity:UUID|display alias]]
///
/// Editors insert tokens when the user picks an entity (type `[[` →
/// autocomplete). Renderers parse into segments and draw links tappable.
/// After an edit, `syncMentions` reconciles the note's tokens with the
/// owner's EventEntityLink records (role .mentioned) so inline mentions
/// and structured backlinks are the same fact.
enum RichTextLinks {

    static let tokenPattern = #"\[\[entity:([0-9A-Fa-f-]{36})(?:\|([^\]]*))?\]\]"#

    // MARK: Segments

    enum Segment: Equatable {
        case text(String)
        case entityLink(id: UUID, alias: String?)
    }

    static func parse(_ source: String) -> [Segment] {
        guard let regex = try? NSRegularExpression(pattern: tokenPattern) else {
            return [.text(source)]
        }
        var segments: [Segment] = []
        var cursor = source.startIndex
        let nsRange = NSRange(source.startIndex..<source.endIndex, in: source)

        for match in regex.matches(in: source, range: nsRange) {
            guard let fullRange = Range(match.range, in: source),
                  let idRange = Range(match.range(at: 1), in: source),
                  let id = UUID(uuidString: String(source[idRange])) else { continue }

            if cursor < fullRange.lowerBound {
                segments.append(.text(String(source[cursor..<fullRange.lowerBound])))
            }
            var alias: String? = nil
            if match.range(at: 2).location != NSNotFound,
               let aliasRange = Range(match.range(at: 2), in: source) {
                alias = String(source[aliasRange])
            }
            segments.append(.entityLink(id: id, alias: alias))
            cursor = fullRange.upperBound
        }
        if cursor < source.endIndex {
            segments.append(.text(String(source[cursor...])))
        }
        return segments.isEmpty ? [.text(source)] : segments
    }

    /// All entity IDs mentioned in a string.
    static func mentionedEntityIDs(in source: String) -> Set<UUID> {
        Set(parse(source).compactMap {
            if case .entityLink(let id, _) = $0 { return id }
            return nil
        })
    }

    /// Text for players. A link shows its alias or the entity's name. When
    /// `resolveName` returns nil the player can't see that entity, so the
    /// alias is dropped too, since it may give the entity away.
    static func plainText(_ source: String, resolveName: (UUID) -> String?) -> String {
        parse(source).map { segment in
            switch segment {
            case .text(let s): return s
            case .entityLink(let id, let alias):
                guard let name = resolveName(id) else { return "(unknown)" }
                return alias ?? name
            }
        }.joined()
    }

    /// Build a token for insertion at edit time.
    static func token(for entityID: UUID, alias: String? = nil) -> String {
        if let alias, !alias.isEmpty {
            return "[[entity:\(entityID.uuidString)|\(alias)]]"
        }
        return "[[entity:\(entityID.uuidString)]]"
    }
}

// MARK: - Mention Sync

extension CalendarEvent {
    /// Reconcile inline [[entity:...]] mentions in the description with
    /// EventEntityLink records. Adds .mentioned links for new mentions and
    /// removes .mentioned links whose token is gone — never touches links
    /// with stronger roles (.present, .affected) the GM set deliberately.
    func syncMentions(resolveEntity: (UUID) -> EntityInstance?) {
        let mentioned = RichTextLinks.mentionedEntityIDs(in: eventDescription)
        let currentLinks = entityLinks ?? []

        for link in currentLinks where link.role == .mentioned {
            if let entityID = link.entity?.id, !mentioned.contains(entityID) {
                entityLinks?.removeAll { $0.id == link.id }
            }
        }
        for entityID in mentioned {
            guard !currentLinks.contains(where: { $0.entity?.id == entityID }),
                  let entity = resolveEntity(entityID) else { continue }
            linkEntity(entity, role: .mentioned)
        }
    }
}

extension StoryThread {
    /// Same reconciliation for thread descriptions against the cast list.
    /// Mentions add cast entries with role .mentioned; explicit .cast
    /// entries are never removed by editing text.
    func syncMentions(resolveEntity: (UUID) -> EntityInstance?) {
        let mentioned = RichTextLinks.mentionedEntityIDs(in: threadDescription)
        let currentLinks = entityLinks ?? []

        for link in currentLinks where link.role == .mentioned {
            if let entityID = link.entity?.id, !mentioned.contains(entityID) {
                entityLinks?.removeAll { $0.id == link.id }
            }
        }
        for entityID in mentioned {
            guard !currentLinks.contains(where: { $0.entity?.id == entityID }),
                  let entity = resolveEntity(entityID) else { continue }
            addCastMember(entity, role: .mentioned)
        }
    }
}
