import Foundation
import SwiftData
import Testing
@testable import Quill

/// The stats a GM chooses to track, and who can see them.
@MainActor
@Suite("Stats")
struct StatTests {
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

    /// Everything the player's browser is ever given.
    private func page(for player: Player) -> String {
        PlayerPage.live(PlayerNotes(campaign: campaign, player: player), path: "/\(player.linkToken)")
            + PlayerPage.saved(campaign: campaign, player: player)
    }

    // MARK: What was typed

    @Test(arguments: [
        ("15", StatEntry.number(15, maximum: nil), "15"),
        (" 24 / 31 ", .number(24, maximum: 31), "24/31"),
        ("−2", .number(-2, maximum: nil), "-2"),
        ("+3", .number(3, maximum: nil), "3"),
        ("D8", .die(.d8), "d8"),
        ("d20", .words("d20"), "d20"),
        ("2d6", .words("2d6"), "2d6"),
        ("24/31 and hasted", .words("24/31 and hasted"), "24/31 and hasted"),
        ("3/0", .words("3/0"), "3/0"),
        ("1/2/3", .words("1/2/3"), "1/2/3"),
        ("99999999999999999999", .words("99999999999999999999"), "99999999999999999999"),
    ])
    func oneBoxReadsEveryKind(typed: String, entry: StatEntry, text: String) {
        #expect(StatEntry(typed) == entry)
        #expect(StatEntry(typed)?.text == text)
        #expect(StatEntry(text) == entry, "what is stored should read back the same")
    }

    @Test func nothingTypedMeansNotTracked() {
        #expect(StatEntry("") == nil)
        #expect(StatEntry("  \n") == nil)
        #expect(StatEntry.typed("", over: StatEntry("24/31")) == nil)
    }

    @Test(arguments: [
        ("24/31", "-7", "17/31"),
        ("24/31", "−30", "0/31"),
        ("24/31", "+5", "29/31"),
        ("24/31", "+50", "31/31"),
        ("24/31", "20", "20/31"),
        ("24/31", "24/35", "24/35"),
        ("24/31", "36/31", "36/31"),
        ("36/31", "+4", "36/31"),
        ("36/31", "-2", "34/31"),
        ("15", "-2", "13"),
        ("15", "18", "18"),
        ("0", "-1", "-1"),
        ("-1", "-2", "-2"),
        ("-1", "+3", "2"),
        ("24/31", "Down", "Down"),
        ("Down", "-3", "-3"),
        ("d8", "12", "12"),
    ])
    func typingOverAnEntry(old: String, typed: String, result: String) {
        #expect(StatEntry.typed(typed, over: StatEntry(old))?.text == result)
    }

    @Test func stepsStopAtTheEnds() {
        #expect(StatEntry("30/31")?.moved(by: 1)?.text == "31/31")
        #expect(StatEntry("31/31")?.moved(by: 1) == nil)
        #expect(StatEntry("0/31")?.moved(by: -1) == nil)
        #expect(StatEntry("0")?.moved(by: -1)?.text == "-1")
        #expect(StatEntry("d10")?.moved(by: 1)?.text == "d12")
        #expect(StatEntry("d12")?.moved(by: 1) == nil)
        #expect(StatEntry("d4")?.moved(by: -1) == nil)
        #expect(StatEntry("Down")?.moved(by: 1) == nil)
        #expect(StatEntry("Down")?.hasSteps == false)
    }

    // MARK: Keeping them

    @Test func eachPlayerHasTheirOwnValue() throws {
        let hp = campaign.addStat(named: "HP")
        ana.setEntry(StatEntry("24/31"), for: hp)
        ana.setEntry(StatEntry("20/31"), for: hp)
        #expect(ana.entry(for: hp)?.text == "20/31")
        #expect(ben.entry(for: hp) == nil)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 1)

        ana.setEntry(nil, for: hp)
        #expect(ana.entry(for: hp) == nil)
        try context.save()
        ana.setEntry(StatEntry("9"), for: hp)
        #expect(ana.entry(for: hp)?.text == "9")
    }

    @Test func undoPutsAValueBack() async throws {
        let hp = campaign.addStat(named: "HP")
        ana.setEntry(StatEntry("24/31"), for: hp)
        try context.save()
        context.undoManager?.removeAllActions()
        context.performUndoable("Change HP") { ana.setEntry(StatEntry("3/31"), for: hp) }
        context.undoManager?.undo()
        #expect(ana.entry(for: hp)?.text == "24/31")

        try await Task.sleep(for: .milliseconds(50))
        context.performUndoable("Change HP") { ana.setEntry(nil, for: hp) }
        #expect(ana.entry(for: hp) == nil)
        try await Task.sleep(for: .milliseconds(50))
        context.undoManager?.undo()
        #expect(ana.entry(for: hp)?.text == "24/31")
    }

    @Test func theGMPutsStatsInOrder() {
        let (hp, ac, luck) = (campaign.addStat(named: "HP"), campaign.addStat(named: "AC"), campaign.addStat(named: "Luck"))
        campaign.moveStat(luck, by: -1)
        #expect(campaign.orderedStats.map(\.name) == ["HP", "Luck", "AC"])
        campaign.moveStat(hp, by: -1)
        campaign.moveStat(ac, by: 1)
        #expect(campaign.orderedStats.map(\.name) == ["HP", "Luck", "AC"])
        campaign.addStat(named: "Speed")
        #expect(campaign.orderedStats.last?.name == "Speed")
    }

    @Test func deletingAStatOrPlayerTakesTheValuesAlong() throws {
        let (hp, ac) = (campaign.addStat(named: "HP"), campaign.addStat(named: "AC"))
        for player in [ana, ben] { for stat in [hp, ac] { player.setEntry(StatEntry("10"), for: stat) } }
        try context.save()
        context.delete(hp)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 2)
        #expect(ana.entry(for: ac)?.text == "10")
        context.delete(ana)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 1)
    }

    // MARK: Who sees them

    @Test func playersSeeTheirOwnStatsOnlyWhenShown() {
        let (hp, doom) = (campaign.addStat(named: "Vigour"), campaign.addStat(named: "Corruption"))
        ana.setEntry(StatEntry("24/31"), for: hp)
        ben.setEntry(StatEntry("17/19"), for: hp)
        ana.setEntry(StatEntry("Marked"), for: doom)
        for hidden in ["Vigour", "24/31", "Corruption", "Marked"] { #expect(!page(for: ana).contains(hidden)) }

        hp.isShared = true
        #expect(page(for: ana).contains("Vigour"))
        #expect(page(for: ana).contains("24/31"))
        #expect(page(for: ben).contains("17/19"))
        #expect(!page(for: ben).contains("24/31"))
        for hidden in ["17/19", "Corruption", "Marked"] { #expect(!page(for: ana).contains(hidden)) }
    }

    @Test func aStatNobodyTracksForAPlayerIsNotNamed() {
        let hp = campaign.addStat(named: "Vigour")
        hp.isShared = true
        ana.setEntry(StatEntry("24/31"), for: hp)
        #expect(!page(for: ben).contains("Vigour"))
        #expect(!page(for: ben).contains("Your stats"))
    }

    @Test func statsAreTextOnThePage() {
        let hp = campaign.addStat(named: "<b>HP</b>")
        hp.isShared = true
        ana.setEntry(StatEntry("<script>1</script>"), for: hp)
        #expect(!page(for: ana).contains("<b>HP"))
        #expect(!page(for: ana).contains("<script>1"))
        #expect(page(for: ana).contains("&lt;script&gt;1"))
    }
}
