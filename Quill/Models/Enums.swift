import Foundation

// MARK: - Property Types

/// The eight supported property types for trait group properties.
enum PropertyType: String, Codable, CaseIterable, Identifiable {
    case number
    case dieValue
    case text
    case enumeration
    case track
    case boolean
    case reference
    case multiReference
    case computed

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

// MARK: - Visibility

/// Controls who can see a trait group or property during P2P sharing.
enum Visibility: String, Codable, CaseIterable, Identifiable {
    case `private` = "private"
    case gmOnly = "gmOnly"
    case partyVisible = "partyVisible"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .private: "Private"
        case .gmOnly: "GM Only"
        case .partyVisible: "Party Visible"
        }
    }

    var iconName: String {
        switch self {
        case .private: "lock.fill"
        case .gmOnly: "eye.slash"
        case .partyVisible: "eye"
        }
    }
}

// MARK: - Die Types

/// Standard polyhedral dice used in TTRPGs.
enum DieType: String, Codable, CaseIterable, Identifiable {
    case d4, d6, d8, d10, d12, d20

    var id: String { rawValue }

    var sides: Int {
        switch self {
        case .d4: 4
        case .d6: 6
        case .d8: 8
        case .d10: 10
        case .d12: 12
        case .d20: 20
        }
    }
}

// MARK: - Campaign Source

/// Whether this campaign was authored locally or received via P2P.
enum CampaignSource: String, Codable {
    case local
    case received
}

// MARK: - Event Category

/// Distinguishes in-fiction events from meta-level session notes.
/// Legacy enum kept for backward compatibility with old data.
enum EventCategory: String, Codable, CaseIterable, Identifiable {
    case narrative
    case session

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .narrative: "Narrative"
        case .session: "Session"
        }
    }
}

// MARK: - Segment Fill

/// Whether a clock segment was filled by a success or failure outcome.
enum SegmentFill: String, Codable, CaseIterable, Identifiable {
    case success
    case failure

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .success: "Success"
        case .failure: "Failure"
        }
    }
}

// MARK: - Navigation

/// Sidebar navigation items within a campaign.
enum SidebarDestination: Hashable {
    case entityType(UUID)
    case schema
    case calendar
    case clocks
    case mechanics
    case search
    case sharing
    case export
    case settings
    case help
}

// MARK: - Calendar Structs

/// A single month in a custom calendar.
struct CalendarMonth: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var dayCount: Int
    var sortOrder: Int
}

/// A named day of the week.
struct WeekDay: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var sortOrder: Int
}

/// A periodic cycle (lunar phases, seasons, etc.).
struct CalendarCycle: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var name: String
    var period: Int
    var phases: [String]
}

/// A specific date in the custom calendar system.
struct CalendarDate: Codable, Hashable, Sendable {
    var year: Int
    var monthIndex: Int
    var day: Int

    /// Decode from Data, safe to call from any isolation context.
    static func from(_ data: Data?) -> CalendarDate? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(CalendarDate.self, from: data)
    }

    /// Encode to Data, safe to call from any isolation context.
    func toData() -> Data? {
        try? JSONEncoder().encode(self)
    }
}
