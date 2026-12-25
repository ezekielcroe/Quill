import Foundation
import SwiftData

/// Someone at the table, with a private link to their own page.
@Model
final class Player: Archivable {
    var id: UUID = UUID()
    var name: String = ""
    var characterName: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()

    /// The secret part of this player's link to the table page. Whoever has
    /// it reads the page as this player, so it never appears in anything
    /// sent to someone else.
    var linkToken: String = ""

    var campaign: Campaign?

    @Relationship(deleteRule: .cascade, inverse: \StatValue.player)
    var statValues: [StatValue]?

    /// Gives the player a new link. The old one stops working at once.
    func resetLink() { linkToken = Self.newLinkToken() }

    /// 128 random bits, too many to guess.
    private static func newLinkToken() -> String {
        (0..<4).map { _ in String(format: "%08x", UInt32.random(in: .min ... .max)) }.joined()
    }

    init(name: String) {
        self.id = UUID()
        self.name = name
        self.createdAt = Date()
        self.linkToken = Self.newLinkToken()
    }
}
