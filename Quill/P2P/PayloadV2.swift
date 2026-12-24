import Foundation

// MARK: - P2P Payload V2

/// Wire format for GM → player pushes. One payload is serialized per
/// recipient, filtered to that player's audience memberships, so the
/// payload never contains anything the recipient may not see — including
/// the image hash manifest.
///
/// Versioning policy:
/// - `version` is the writer's format version.
/// - `minReaderVersion` is the oldest reader that can safely apply it.
///   Receivers reject payloads whose minReaderVersion exceeds their own
///   CURRENT_VERSION with a human-readable message.
/// - Within a major version, unknown keys are tolerated (Codable default).
/// - Fields are never reused or repurposed — only added.
enum PayloadV2 {

    static let CURRENT_VERSION = 3
    static let MIN_READER_VERSION = 3

    // MARK: Envelope

    struct Push: Codable {
        var version: Int = CURRENT_VERSION
        var minReaderVersion: Int = MIN_READER_VERSION
        let campaignID: String
        let campaignName: String
        let pushDate: Date
        /// The roster slot this payload was filtered for.
        let recipientPlayerID: String?

        let calendar: CalendarPayload?
        let eventTypes: [EventTypePayload]
        let traitGroups: [TraitGroupPayload]
        let entityTypes: [EntityTypePayload]
        let entities: [EntityPayload]
        let threads: [ThreadPayload]
        let clocks: [ClockPayload]
        let events: [EventPayload]
        let mechanics: [MechanicPayload]
        let handouts: [HandoutPayload]

        /// Cross-library links, filtered: a link ships only when both
        /// endpoints are visible to the recipient.
        let eventEntityLinks: [EventEntityLinkPayload]
        let eventThreadLinks: [EventThreadLinkPayload]
        let threadEntityLinks: [ThreadEntityLinkPayload]

        /// Content hashes of images the recipient may see. Bytes never
        /// ride in the JSON — the receiver requests hashes it lacks and
        /// transfer uses MCSession.sendResource.
        let imageManifest: [ImageManifestEntry]
    }

    // MARK: Calendar

    struct CalendarPayload: Codable {
        let epochName: String
        let startingYear: Int
        let structureVersion: Int
        let months: [CalendarMonth]
        let weekDays: [WeekDay]
        let cycles: [CalendarCycle]
        let currentEpochDay: Int?
    }

    // MARK: Schema

    struct EventTypePayload: Codable {
        let id: String
        let name: String
        let iconName: String
        let colorHex: String
        let sortOrder: Int
        let seedKey: String?
    }

    struct TraitGroupPayload: Codable {
        let id: String
        let name: String
        let sortOrder: Int
        /// Only properties visible to the recipient.
        let properties: [PropertyDefinitionPayload]
    }

    struct PropertyDefinitionPayload: Codable {
        let id: String
        let name: String
        let type: String
        let sortOrder: Int
        // Display configuration the player view needs.
        let isDecimal: Bool
        let trackSegments: Int?
        let isTag: Bool
    }

    struct EntityTypePayload: Codable {
        let id: String
        let name: String
        let iconName: String
        let colorHex: String
        let sortOrder: Int
        /// Ordered trait group IDs (already filtered to shipped groups).
        let traitGroupIDs: [String]
        /// Inline properties visible to the recipient.
        let inlineProperties: [PropertyDefinitionPayload]
    }

    // MARK: Entities

    struct EntityPayload: Codable {
        let id: String
        let name: String
        /// Plain-text rendering; link tokens resolve GM-side so hidden
        /// entity names never leak through raw tokens.
        let description: String
        let entityTypeID: String
        let isRetired: Bool
        let modifiedAt: Date
        let values: [PropertyValuePayload]
        /// Content hashes of this entity's visible images, in sort order.
        let imageHashes: [String]
    }

    struct PropertyValuePayload: Codable {
        let propertyDefinitionID: String
        let numberValue: Double?
        let textValue: String?
        let boolValue: Bool?
        let dieType: String?
        let dieQuantity: Int?
        let enumValue: String?
        let trackFilledSegments: Int?
        /// Reference targets by ID + snapshot name. The ID resolves when
        /// the target shipped too; the name renders when it didn't.
        let referencedEntityID: String?
        let referencedEntityName: String?
        let multiReferences: [ReferenceSnapshot]?
        /// Computed properties ship as evaluated results — formulas may
        /// reference gm-only inputs, so they never leave the GM device.
        let computedResult: Double?
    }

    struct ReferenceSnapshot: Codable {
        let entityID: String
        let entityName: String
    }

    // MARK: Narrative / Temporal

    struct ThreadPayload: Codable {
        let id: String
        let name: String
        let description: String
        let status: String
        let sortOrder: Int
        let modifiedAt: Date
        let imageHashes: [String]
    }

    struct ClockPayload: Codable {
        let id: String
        let name: String
        let description: String
        let totalSegments: Int
        let sortOrder: Int
        /// Nil when the owning thread is hidden from this recipient —
        /// the "a clock is ticking and you don't know for what" case.
        let threadID: String?
        let fills: [String]
    }

    struct EventPayload: Codable {
        let id: String
        let name: String
        let description: String
        let eventTypeID: String?
        let startEpochDay: Int?
        let endEpochDay: Int?
        let sortOrder: Int
        let modifiedAt: Date
        let imageHashes: [String]
    }

    struct MechanicPayload: Codable {
        let id: String
        let name: String
        let procedureDescription: String
        let notes: String
        let sortOrder: Int
    }

    struct HandoutPayload: Codable {
        let id: String
        let name: String
        let text: String
        let hasImage: Bool
        let modifiedAt: Date
        /// What it is attached to, when the recipient can see that too.
        let entityID: String?
        let threadID: String?
        let eventID: String?
    }

    // MARK: Links

    struct EventEntityLinkPayload: Codable {
        let eventID: String
        let entityID: String
        let role: String
        let sortOrder: Int
    }

    struct EventThreadLinkPayload: Codable {
        let eventID: String
        let threadID: String
        let note: String
    }

    struct ThreadEntityLinkPayload: Codable {
        let threadID: String
        let entityID: String
        let role: String
        let sortOrder: Int
    }

    // MARK: Images

    struct ImageManifestEntry: Codable {
        let contentHash: String
        let pixelWidth: Int
        let pixelHeight: Int
    }

    // MARK: Encoding

    static func encode(_ push: Push) throws -> Data {
        let encoder = JSONEncoder()
        // ISO 8601 drops fractions of a second, which hid quick successive edits.
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(push)
    }

    enum DecodeError: Error, LocalizedError {
        case newerThanReader(minReaderVersion: Int)
        case malformed(String)

        var errorDescription: String? {
            switch self {
            case .newerThanReader:
                return "The host is running a newer version of Quill. Update this device to join."
            case .malformed(let detail):
                return "Could not read the shared campaign: \(detail)"
            }
        }
    }

    static func decode(_ data: Data) throws -> Push {
        // Peek at version fields before full decode so a future-format
        // payload produces the right error, not a Codable failure.
        struct VersionProbe: Codable {
            var version: Int?
            var minReaderVersion: Int?
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970

        let probe = try? decoder.decode(VersionProbe.self, from: data)
        if let minReader = probe?.minReaderVersion, minReader > CURRENT_VERSION {
            throw DecodeError.newerThanReader(minReaderVersion: minReader)
        }
        do {
            return try decoder.decode(Push.self, from: data)
        } catch {
            throw DecodeError.malformed(error.localizedDescription)
        }
    }
}
