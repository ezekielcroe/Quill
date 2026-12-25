import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import Quill

/// Ideas go in quickly, and come out as things the table can follow.
@MainActor
@Suite("Bank")
struct BankTests {
    let context: ModelContext
    let campaign: Campaign
    let ana: Player
    let ben: Player

    init() throws {
        context = try TestStore.context()
        campaign = Campaign(name: "Ironvale")
        context.insert(campaign)
        ana = Player(name: "Ana")
        ben = Player(name: "Ben")
        for player in [ana, ben] { context.insert(player); player.campaign = campaign }
        try context.save()
    }

    private func bank(_ text: String, picture: Data? = nil, tags: [Quill.Tag] = []) throws -> Note {
        try #require(Bank.add([text], picture: picture, tags: tags, to: campaign, context: context).first)
    }

    private func page(for player: Player) -> String {
        PlayerPage.live(PlayerNotes(campaign: campaign, player: player), path: "/\(player.linkToken)")
    }

    private static let picture: Data = {
        let canvas = CGContext(data: nil, width: 40, height: 30, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let output = NSMutableData()
        let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, canvas.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return output as Data
    }()

    // MARK: Getting ideas in

    @Test func notesKeepTheOrderTheyWerePastedIn() {
        Bank.add([" First ", "", "Second\nwith more", "  \n "], to: campaign, context: context)
        let listed = (campaign.notes ?? []).sorted { $0.createdAt > $1.createdAt }
        #expect(listed.map(\.text) == ["First", "Second\nwith more"])
        #expect(Bank.add(["  "], to: campaign, context: context).isEmpty)
    }

    @Test func aPictureCanBeANoteByItself() throws {
        let note = try bank("", picture: Self.picture)
        #expect(note.hasImage)
        #expect(note.displayName == "Picture")
        #expect(Excerpt(of: note).name == "Picture")
    }

    @Test func undoTakesBackAWholePaste() throws {
        context.undoManager?.removeAllActions()
        Bank.add(["One", "Two", "Three"], to: campaign, context: context)
        #expect(context.undoManager?.undoActionName == "Add Notes")
        context.undoManager?.undo()
        #expect(try context.fetchCount(FetchDescriptor<Note>()) == 0)
    }

    // MARK: Splitting

    @Test func documentsAreCutAtTheirHeadings() {
        let text = "Before\r\n# People\r\n## Mo\r\nRuns the inn.\r\n\r\nOwes money.\r\n## Ferryman\r\n#not a heading"
        #expect(NoteSplit.suggested(for: text) == .headings)
        #expect(NoteSplit.headings.pieces(of: text)
            == ["Before", "People", "Mo\nRuns the inn.\n\nOwes money.", "Ferryman\n#not a heading"])
    }

    @Test func plainTextIsCutAtBlankLines() {
        let text = "Mo\nRuns the inn.\n \nThe bell\n\n\n\nThe ferry"
        #expect(NoteSplit.suggested(for: text) == .blankLines)
        #expect(NoteSplit.blankLines.pieces(of: text) == ["Mo\nRuns the inn.", "The bell", "The ferry"])
    }

    @Test func listsAreCutAtEveryLine() {
        let text = "- Mo\n* The bell\n  • The ferry\nTwo-faced priest"
        #expect(NoteSplit.suggested(for: text) == .lines)
        #expect(NoteSplit.lines.pieces(of: text) == ["Mo", "The bell", "The ferry", "Two-faced priest"])
    }

    @Test func aSingleIdeaIsLeftWhole() {
        #expect(NoteSplit.suggested(for: "") == nil)
        #expect(NoteSplit.suggested(for: "Mo owes the cult money") == nil)
        #expect(NoteSplit.suggested(for: "Mo\n\nOwes the cult money.\nSince the flood.") == nil)
        #expect(NoteSplit.suggested(for: "# Mo\nOwes the cult money.") == nil)
    }

    // MARK: Making something

    @Test func whateverIsMadeStartsWithTheGMAndLeavesTheNoteAlone() throws {
        let text = "Bell under the lake\nIt rings at low tide."
        for product in Bank.Product.allCases {
            let note = try bank(text, picture: Self.picture, tags: [campaign.addTag(named: "Rumour")])
            let item = Bank.make(product, from: Excerpt(of: note), in: campaign, context: context)
            #expect(item.name == "Bell under the lake")
            #expect(item.text == "It rings at low tide.")
            #expect(item.audience.kind == .gmOnly)
            #expect(item.campaign == campaign)
            #expect(note.uses.map(\.id) == [item.id])
            #expect((item as? any Taggable).map { $0.tags?.map(\.name) == ["Rumour"] } ?? true)
            #expect((item as? any Pictured).map { $0.imageData == note.imageData } ?? true)

            item.text = "Trimmed"
            #expect(note.text == text)
        }
        #expect(!page(for: ana).contains("Bell"))
    }

    @Test func aTrackKeepsItsNoteToo() throws {
        let note = try bank("The Watch closes in\nOne step for every alarm.")
        let track = Track(name: "The Watch")
        context.insert(track)
        track.campaign = campaign
        Bank.fill(track, from: Excerpt(of: note))
        #expect(track.text == "One step for every alarm.")
        #expect(note.uses.map(\.id) == [track.id])
    }

    @Test func notesCanBeLinkedAndUnlinked() throws {
        let note = try bank("Mo")
        let thread = StoryThread(name: "The cult")
        context.insert(thread)
        thread.campaign = campaign
        thread.toggleLink(to: note)
        #expect(note.isUsed)
        for _ in 0..<2 { Bank.make(.handout, from: Excerpt(of: note), in: campaign, context: context) }
        #expect(note.usesSummary == "1 thread, 2 handouts")
        for handout in campaign.allHandouts { handout.toggleLink(to: note) }
        thread.toggleLink(to: note)
        #expect(!note.isUsed)
    }

    @Test func aSelectionIsUsedWithoutTheRest() throws {
        let note = try bank("Mo\nThe ferry never sank.\nMo is a traitor.", picture: Self.picture)
        let excerpt = Excerpt(of: note, selection: " The ferry never sank.\n")
        #expect(excerpt.name == "The ferry never sank.")
        #expect(excerpt.text.isEmpty)
        #expect(!excerpt.includesPicture)
        #expect(Excerpt(of: note, selection: " \n").name == "Mo")
    }

    @Test func aLongFirstLineStaysInTheText() throws {
        let line = "Mo the innkeeper owes the cult money because he borrowed it after the flood, and nobody in town knows"
        let excerpt = Excerpt(of: try bank(line + "\nAsk about the boat."))
        #expect(excerpt.name == "Mo the innkeeper owes the cult money because he borrowed it…")
        #expect(excerpt.text == line + "\nAsk about the boat.")
        #expect(Excerpt(of: try bank(String(repeating: "x", count: 200))).name.count == 61)
    }

    // MARK: Sharing

    @Test func sharingSendsOnlyWhatWasShown() throws {
        let note = try bank("Ferry logbook\nSix crossed.\nMo is a traitor.", tags: [campaign.addTag(named: "Clue")])
        var excerpt = Excerpt(of: note)
        excerpt.text = "Six crossed."
        Bank.share(excerpt, with: .only([ana.id]), in: campaign, context: context)

        #expect(page(for: ana).contains("Ferry logbook"))
        #expect(page(for: ana).contains("Six crossed."))
        for hidden in ["traitor", "Clue", note.id.uuidString] { #expect(!page(for: ana).contains(hidden)) }
        #expect(!page(for: ben).contains("Ferry"))
        #expect(campaign.shareHistory.map(\.itemName) == ["Ferry logbook"])
        #expect(note.isUsed)
    }

    @Test func undoTakesBackAShareInOneStep() throws {
        let note = try bank("Ferry logbook\nSix crossed.")
        context.undoManager?.removeAllActions()
        Bank.share(Excerpt(of: note), with: .party, in: campaign, context: context)
        #expect(page(for: ana).contains("Ferry"))
        #expect(context.undoManager?.undoActionName == "Share Note")
        context.undoManager?.undo()
        #expect(!page(for: ana).contains("Ferry"))
        #expect(campaign.allHandouts.isEmpty)
        #expect(campaign.shareHistory.isEmpty)
        #expect(!note.isUsed)
        #expect(context.undoManager?.canUndo == false)
    }
}
