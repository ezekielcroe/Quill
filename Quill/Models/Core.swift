import Foundation
import CryptoKit

// MARK: - Audience

/// Who can see a record when the campaign is pushed to the table.
/// Replaces the old three-state Visibility enum. Used uniformly by traits,
/// properties, threads, events, clocks, images, and attachments.
enum AudienceKind: String, Codable {
    case gmOnly
    case party
    case players
}

struct Audience: Codable, Hashable, Sendable {
    var kind: AudienceKind = .party
    /// Player roster IDs. Only meaningful when kind == .players.
    var playerIDs: Set<UUID> = []

    static let gmOnly = Audience(kind: .gmOnly)
    static let party = Audience(kind: .party)
    static func only(_ ids: Set<UUID>) -> Audience { Audience(kind: .players, playerIDs: ids) }

    /// Whether a given player may see this record. Pass nil for the GM,
    /// who sees everything.
    func includes(player: UUID?) -> Bool {
        guard let player else { return true }
        switch kind {
        case .gmOnly: return false
        case .party: return true
        case .players: return playerIDs.contains(player)
        }
    }

    var displayName: String {
        switch kind {
        case .gmOnly: return "GM Only"
        case .party: return "Party"
        case .players: return playerIDs.count == 1 ? "1 Player" : "\(playerIDs.count) Players"
        }
    }

    var iconName: String {
        switch kind {
        case .gmOnly: return "eye.slash"
        case .party: return "person.3"
        case .players: return "person.badge.key"
        }
    }

    // MARK: Data round-trip for SwiftData storage

    static func from(_ data: Data?) -> Audience {
        guard let data,
              let audience = try? JSONDecoder().decode(Audience.self, from: data) else {
            return .party
        }
        return audience
    }

    func toData() -> Data? {
        try? JSONEncoder().encode(self)
    }
}

// MARK: - Property Types

enum PropertyType: String, Codable, CaseIterable, Identifiable {
    case number, dieValue, text, enumeration, track, boolean
    case reference, multiReference, computed

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .number: "Number"
        case .dieValue: "Die Value"
        case .text: "Text"
        case .enumeration: "Enum"
        case .track: "Track"
        case .boolean: "Boolean"
        case .reference: "Reference"
        case .multiReference: "Multi-Reference"
        case .computed: "Computed"
        }
    }

    var iconName: String {
        switch self {
        case .number: "number"
        case .dieValue: "die.face.5"
        case .text: "text.alignleft"
        case .enumeration: "list.bullet"
        case .track: "chart.bar.fill"
        case .boolean: "checkmark.circle"
        case .reference: "link"
        case .multiReference: "list.star"
        case .computed: "function"
        }
    }
}

enum DieType: String, Codable, CaseIterable, Identifiable {
    case d4, d6, d8, d10, d12, d20
    var id: String { rawValue }
    var sides: Int {
        switch self {
        case .d4: 4; case .d6: 6; case .d8: 8
        case .d10: 10; case .d12: 12; case .d20: 20
        }
    }
}

// MARK: - Campaign / Narrative Enums

enum CampaignSource: String, Codable {
    case local
    case received
}

enum ThreadStatus: String, Codable, CaseIterable, Identifiable {
    case active
    case resolved
    case abandoned
    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

enum SegmentFill: String, Codable, CaseIterable, Identifiable {
    case success
    case failure
    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

/// The role an entity plays in an event or thread attachment.
enum EntityRole: String, Codable, CaseIterable, Identifiable {
    case present    // took part
    case mentioned  // referenced in notes (inline links materialize as this)
    case affected   // acted upon
    case cast       // thread cast membership
    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

// MARK: - Archival

/// Uniform soft-delete state. Every user-facing record supports archiving;
/// hard delete always requires confirmation in the UI layer.
protocol Archivable: AnyObject {
    var isArchived: Bool { get set }
}

// MARK: - Deterministic IDs (seeding)

/// Deterministic UUIDs for seeded records. The same (campaignID, seedKey)
/// always yields the same UUID, so CloudKit merges from two devices collide
/// on identity instead of duplicating, and repair passes can dedupe by key.
enum DeterministicID {
    private static let namespace = "app.quill.seed.v1"

    static func uuid(campaignID: UUID, seedKey: String) -> UUID {
        let input = "\(namespace):\(campaignID.uuidString):\(seedKey)"
        let digest = SHA256.hash(data: Data(input.utf8))
        var bytes = Array(digest.prefix(16))
        // RFC 4122 version 5-style bits (name-based).
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3],
                           bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
