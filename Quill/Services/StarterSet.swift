import Foundation
import SwiftData

/// What the tables of one game usually follow, so that a new campaign is ready
/// to use. Each game is a file in Starters, and adding one adds the game.
/// Nothing in a set is shown to players until the GM shares it.
struct StarterSet: Decodable, Identifiable, Hashable {
    let name: String
    let stats: [String]
    private let tracks: [StarterTrack]?
    private let tags: [StarterTag]?
    let calendar: CalendarPlan?

    var id: String { name }

    static let all: [StarterSet] = files
        .compactMap { try? JSONDecoder().decode(StarterSet.self, from: Data(contentsOf: $0)) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    static var files: [URL] {
        (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("starter-") }
    }

    /// What choosing this game adds.
    var summary: String {
        let extras = (tracks ?? []).map { "a \($0.name) track" } + (tags == nil ? [] : ["tags for your notes"])
        return "Starts each player's table with \(stats.formatted(.list(type: .and))). "
            + (extras.isEmpty ? "" : "Adds \(extras.formatted(.list(type: .and))). ")
            + "You can change all of it later."
    }

    /// The campaign needs to be in the store already.
    func fill(_ campaign: Campaign) {
        for stat in stats { campaign.addStat(named: stat) }
        for item in tracks ?? [] {
            let track = Track(name: item.name, shape: item.shape, limit: item.limit)
            campaign.modelContext?.insert(track)
            track.campaign = campaign
            if let dice = item.dice { track.setDice(dice) }
        }
        for item in tags ?? [] {
            let tag = Tag(name: item.name, color: item.color)
            campaign.modelContext?.insert(tag)
            tag.campaign = campaign
        }
    }

    static func == (a: StarterSet, b: StarterSet) -> Bool { a.name == b.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

private struct StarterTag: Decodable {
    let name: String
    let color: Tag.Color
}

/// Dice are written as "d6", and shapes as "segments", "number" or "dice".
private struct StarterTrack: Decodable {
    let name: String
    let shape: Track.Shape
    let limit: Int?
    let dice: [Die]?

    private enum Key: CodingKey { case name, shape, limit, dice }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: Key.self)
        name = try values.decode(String.self, forKey: .name)
        shape = try values.decode(Track.Shape.self, forKey: .shape)
        limit = try values.decodeIfPresent(Int.self, forKey: .limit)
        dice = try values.decodeIfPresent([String].self, forKey: .dice)?.map { text in
            guard let die = Die.allCases.first(where: { $0.name == text }) else {
                throw DecodingError.dataCorruptedError(forKey: .dice, in: values, debugDescription: "No die is called \(text)")
            }
            return die
        }
    }
}
