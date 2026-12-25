import Foundation

/// Who can see something. Everything starts as GM only.
struct Audience: Codable, Hashable, Sendable {
    enum Kind: String, Codable {
        case gmOnly
        case party
        case players
    }

    var kind: Kind = .gmOnly
    /// Player roster IDs. Only meaningful when kind == .players.
    var playerIDs: Set<UUID> = []

    static let gmOnly = Audience(kind: .gmOnly)
    static let party = Audience(kind: .party)
    static func only(_ ids: Set<UUID>) -> Audience { Audience(kind: .players, playerIDs: ids) }

    func includes(player: UUID) -> Bool {
        switch kind {
        case .gmOnly: false
        case .party: true
        case .players: playerIDs.contains(player)
        }
    }

    /// The players who can see this, out of a roster.
    func recipients(in roster: Set<UUID>) -> Set<UUID> {
        roster.filter { includes(player: $0) }
    }

    /// Who can see this now but couldn't before, or nil if nobody.
    func gained(since previous: Audience, roster: Set<UUID>) -> Audience? {
        if kind == .party {
            if previous.kind == .party { return nil }
            if previous.kind == .gmOnly { return .party }
        }
        let added = recipients(in: roster).subtracting(previous.recipients(in: roster))
        return added.isEmpty ? nil : .only(added)
    }

    /// The same audience with one player added or left out. Players who are no
    /// longer in the roster drop out too, and with nobody left it is GM only.
    func setting(_ player: UUID, isIncluded: Bool, roster: Set<UUID>) -> Audience {
        var ids = kind == .players ? playerIDs.intersection(roster) : []
        if isIncluded { ids.insert(player) } else { ids.remove(player) }
        return ids.isEmpty ? .gmOnly : .only(ids)
    }

    // MARK: Storage

    /// A missing or unreadable setting means GM only, so a fault can hide
    /// something but never reveal it.
    static func from(_ data: Data?) -> Audience {
        data.flatMap { try? JSONDecoder().decode(Audience.self, from: $0) } ?? .gmOnly
    }

    func toData() -> Data? {
        try? JSONEncoder().encode(self)
    }
}
