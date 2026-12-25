import Foundation
import SwiftData

/// The one place that changes who can see something. Each change is a single
/// undo step and adds to the sharing history.
enum ShareService {
    static func setAudience(_ audience: Audience, for item: any Shareable,
                            in campaign: Campaign, context: ModelContext) {
        context.performUndoable("Change Visibility") {
            let previous = item.audience
            item.audience = audience
            item.touch()

            let roster = Set(campaign.activePlayers.map(\.id))
            if let gained = audience.gained(since: previous, roster: roster) {
                add(ShareRecord(item: item, audience: gained, isTakenBack: false), to: campaign, context: context)
            }
            if let lost = previous.gained(since: audience, roster: roster) {
                add(ShareRecord(item: item, audience: lost, isTakenBack: true), to: campaign, context: context)
            }
        }
    }

    private static func add(_ record: ShareRecord, to campaign: Campaign, context: ModelContext) {
        context.insert(record)
        record.campaign = campaign
    }
}
