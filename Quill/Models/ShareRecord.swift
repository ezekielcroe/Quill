import Foundation
import SwiftData

/// One line of the sharing history: what was shared or taken back, with
/// whom, and when. The name is a copy, so the history still reads correctly
/// after the item is renamed or deleted.
@Model
final class ShareRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var itemID: UUID = UUID()
    var itemName: String = ""
    var isTakenBack: Bool = false
    var audienceData: Data?

    var campaign: Campaign?

    /// The players this line is about, which may be fewer than everyone who
    /// can see the item.
    var audience: Audience { Audience.from(audienceData) }

    init(item: any Shareable, audience: Audience, isTakenBack: Bool) {
        self.id = UUID()
        self.date = Date()
        self.itemID = item.id
        self.itemName = item.name
        self.isTakenBack = isTakenBack
        self.audienceData = audience.toData()
    }
}
