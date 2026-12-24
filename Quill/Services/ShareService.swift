import Foundation
import SwiftData

/// The one place that changes who can see something. Each change is a single
/// undo step and adds to the sharing history.
///
/// Visibility on a single property is part of the campaign's setup, so it is
/// not recorded here.
enum ShareService {

    static func setAudience(_ audience: Audience, for item: some Shareable,
                            in campaign: Campaign, context: ModelContext) {
        update([item], in: campaign, context: context) {
            item.audience = audience
            item.touch()
        }
    }

    /// Sets who can see one section of one entity. Pass nil to go back to the
    /// section's usual setting.
    static func setAudience(_ audience: Audience?, forSection group: TraitGroup, on entity: EntityInstance,
                            in campaign: Campaign, context: ModelContext) {
        update([entity], in: campaign, context: context) {
            var overrides = entity.audienceOverrides
            overrides[group.id] = audience
            entity.audienceOverrides = overrides
            entity.touch()
        }
    }

    /// Sets a section's usual visibility, for every entity that doesn't have
    /// its own setting.
    static func setUsualAudience(_ audience: Audience, forSection group: TraitGroup,
                                 in campaign: Campaign, context: ModelContext) {
        let entities = (group.entityTypeLinks ?? []).compactMap(\.entityType).flatMap(\.allInstances)
        update(entities, in: campaign, context: context) {
            group.audience = audience
        }
    }

    private static func update(_ items: [any Shareable], in campaign: Campaign,
                               context: ModelContext, change: () -> Void) {
        context.performUndoable("Change Visibility") {
            let before = items.flatMap(\.shareParts)
            change()
            let after = items.flatMap(\.shareParts)
            let roster = Set(campaign.allPlayers.filter { !$0.isArchived }.map(\.id))
            for (old, new) in zip(before, after) {
                if let gained = new.audience.gained(since: old.audience, roster: roster) {
                    add(ShareRecord(part: new, audience: gained, isTakenBack: false), to: campaign, context: context)
                }
                if let lost = old.audience.gained(since: new.audience, roster: roster) {
                    add(ShareRecord(part: new, audience: lost, isTakenBack: true), to: campaign, context: context)
                }
            }
        }
    }

    private static func add(_ record: ShareRecord, to campaign: Campaign, context: ModelContext) {
        context.insert(record)
        record.campaign = campaign
    }
}
