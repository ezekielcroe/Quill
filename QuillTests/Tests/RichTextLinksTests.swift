import Testing
import Foundation
import SwiftData
@testable import Quill

// MARK: - RichTextLinks

@MainActor
@Suite("RichTextLinks")
struct RichTextLinksTests {

    @Test func parsePlainText() {
        let segments = RichTextLinks.parse("no links here")
        #expect(segments == [.text("no links here")])
    }

    @Test func parseTokenWithoutAlias() {
        let id = UUID()
        let segments = RichTextLinks.parse("met [[entity:\(id.uuidString)]] today")
        #expect(segments == [.text("met "), .entityLink(id: id, alias: nil), .text(" today")])
    }

    @Test func parseTokenWithAlias() {
        let id = UUID()
        let segments = RichTextLinks.parse("[[entity:\(id.uuidString)|the old man]]")
        #expect(segments == [.entityLink(id: id, alias: "the old man")])
    }

    @Test func malformedTokenStaysText() {
        let segments = RichTextLinks.parse("[[entity:not-a-uuid]]")
        #expect(segments == [.text("[[entity:not-a-uuid]]")])
    }

    @Test func mentionedIDsDeduplicated() {
        let id = UUID()
        let source = "[[entity:\(id.uuidString)]] and again [[entity:\(id.uuidString)|alias]]"
        #expect(RichTextLinks.mentionedEntityIDs(in: source) == [id])
    }

    @Test func plainTextRendering() {
        let known = UUID(), unknown = UUID()
        let source = "saw [[entity:\(known.uuidString)]] and [[entity:\(unknown.uuidString)]]"
        let rendered = RichTextLinks.plainText(source) { id in
            id == known ? "Mira" : nil
        }
        #expect(rendered == "saw Mira and (unknown)")
    }

    @Test func aliasWinsInPlainText() {
        let id = UUID()
        let rendered = RichTextLinks.plainText("[[entity:\(id.uuidString)|the stranger]]") { _ in "Mira" }
        #expect(rendered == "the stranger")
    }

    // MARK: Mention sync

    private func makeFixture() throws -> (ModelContext, Campaign, CalendarEvent, EntityInstance, EntityInstance) {
        let container = try QuillContainer.makeInMemory()
        let context = container.mainContext
        let campaign = Campaign(name: "Test")
        context.insert(campaign)
        let type = EntityType(name: "NPC")
        type.campaign = campaign
        context.insert(type)
        let mira = EntityInstance(name: "Mira", entityType: type, campaign: campaign)
        let bram = EntityInstance(name: "Bram", entityType: type, campaign: campaign)
        context.insert(mira); context.insert(bram)
        let event = CalendarEvent(name: "Market day")
        event.campaign = campaign
        context.insert(event)
        return (context, campaign, event, mira, bram)
    }

    @Test func syncAddsMentionLink() throws {
        let (_, campaign, event, mira, _) = try makeFixture()
        event.eventDescription = "spoke with [[entity:\(mira.id.uuidString)]]"
        event.syncMentions { id in campaign.allEntityInstances.first { $0.id == id } }

        let links = event.entityLinks ?? []
        #expect(links.count == 1)
        #expect(links.first?.entity?.id == mira.id)
        #expect(links.first?.role == .mentioned)
    }

    @Test func syncRemovesStaleMention() throws {
        let (_, campaign, event, mira, _) = try makeFixture()
        let resolve: (UUID) -> EntityInstance? = { id in campaign.allEntityInstances.first { $0.id == id } }

        event.eventDescription = "spoke with [[entity:\(mira.id.uuidString)]]"
        event.syncMentions(resolveEntity: resolve)
        event.eventDescription = "spoke with nobody"
        event.syncMentions(resolveEntity: resolve)

        #expect((event.entityLinks ?? []).isEmpty)
    }

    @Test func syncNeverDowngradesStrongerRoles() throws {
        let (_, campaign, event, mira, bram) = try makeFixture()
        let resolve: (UUID) -> EntityInstance? = { id in campaign.allEntityInstances.first { $0.id == id } }

        // GM deliberately marked Bram present; text mentions only Mira.
        event.linkEntity(bram, role: .present)
        event.eventDescription = "[[entity:\(mira.id.uuidString)]] argued"
        event.syncMentions(resolveEntity: resolve)

        // Removing the Mira token must not touch Bram's .present link.
        event.eventDescription = "an argument broke out"
        event.syncMentions(resolveEntity: resolve)

        let links = event.entityLinks ?? []
        #expect(links.count == 1)
        #expect(links.first?.entity?.id == bram.id)
        #expect(links.first?.role == .present)
    }

    @Test func syncDoesNotDuplicateExistingLink() throws {
        let (_, campaign, event, mira, _) = try makeFixture()
        event.linkEntity(mira, role: .present)
        event.eventDescription = "[[entity:\(mira.id.uuidString)]] spoke"
        event.syncMentions { id in campaign.allEntityInstances.first { $0.id == id } }

        // Mention of an entity already linked .present adds nothing.
        let links = event.entityLinks ?? []
        #expect(links.count == 1)
        #expect(links.first?.role == .present)
    }
}
