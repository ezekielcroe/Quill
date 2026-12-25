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

    /// A row with this typed in its value.
    private func line(_ typed: String) -> StatLine { StatLine().typing(typed) }

    @Test(arguments: [
        ("15", StatEntry.number(15), "15"),
        ("−2", .number(-2), "-2"),
        ("+3", .number(3), "3"),
        ("D8", .die(.d8), "d8"),
        ("d20", .words("d20"), "d20"),
        ("2d6", .words("2d6"), "2d6"),
        ("24/31 and hasted", .words("24/31 and hasted"), "24/31 and hasted"),
        ("3/0", .words("3/0"), "3/0"),
        ("1/2/3", .words("1/2/3"), "1/2/3"),
        ("99999999999999999999", .words("99999999999999999999"), "99999999999999999999"),
    ])
    func aValueCanBeEveryKind(typed: String, entry: StatEntry, text: String) {
        #expect(line(typed) == StatLine(entry: entry))
        #expect(line(typed).text == text)
        #expect(StatEntry(text) == entry, "what is stored should read back the same")
    }

    @Test func aMaximumCanBeTypedWithTheValue() {
        #expect(line(" 24 / 31 ") == StatLine(entry: .number(24), maximum: 31))
        #expect(line(" 24 / 31 ").text == "24/31")
    }

    @Test func nothingTypedMeansNotTracked() {
        #expect(!line("").isTracked)
        #expect(!line("  \n").isTracked)
        let emptied = line("24/31").typing("")
        #expect(!emptied.isTracked && emptied.text.isEmpty)
        #expect(emptied.typing("30").text == "30/31", "the maximum has a cell of its own")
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
    func typingOverAValue(old: String, typed: String, result: String) {
        #expect(line(old).typing(typed).text == result)
    }

    @Test func stepsStopAtTheEnds() {
        #expect(line("30/31").moved(by: 1)?.text == "31/31")
        #expect(line("31/31").moved(by: 1) == nil)
        #expect(line("0/31").moved(by: -1) == nil)
        #expect(line("0").moved(by: -1)?.text == "-1")
        #expect(line("d10").moved(by: 1)?.text == "d12")
        #expect(line("d12").moved(by: 1) == nil)
        #expect(line("d4").moved(by: -1) == nil)
        #expect(line("Down").moved(by: 1) == nil)
        #expect(StatEntry("Down")?.hasSteps == false)
        #expect(StatLine().moved(by: 1) == nil)
    }

    @Test func aMinimumStopsANumberOnTheWayDown() {
        let dying = StatLine(entry: .number(-9), maximum: 31, minimum: -10)
        #expect(dying.moved(by: -1)?.entry == .number(-10))
        #expect(dying.moved(by: -1)?.moved(by: -1) == nil)
        #expect(StatLine(entry: .number(12), minimum: 10).typing("-7").entry == .number(10))
        #expect(StatLine(entry: .number(8), minimum: 10).moved(by: -1) == nil, "already below, so it stays")
        #expect(StatLine(entry: .number(8), minimum: 10).moved(by: 1)?.entry == .number(9))
    }

    @Test func aLimitIsAWholeNumberOrNothing() {
        #expect(StatLine.tidyLimit(" 31 ") == "31")
        #expect(StatLine.tidyLimit("−10") == "-10")
        #expect(StatLine.tidyLimit("  ") == "")
        #expect(StatLine.tidyLimit("lots") == nil)
    }

    // MARK: Columns

    @Test func aHiddenColumnKeepsItsCellsButHasNoEffect() {
        let hp = campaign.addStat(named: "HP")
        campaign.statColumns = [.maximum, .minimum, .note]
        ana.setLine(StatLine(entry: .number(30), maximum: 31, minimum: 5, note: "Cursed"), for: hp)

        campaign.statColumns = []
        #expect(ana.line(for: hp) == StatLine(entry: .number(30)))
        ana.setLine(ana.line(for: hp).typing("40"), for: hp)
        #expect(ana.line(for: hp).text == "40")

        campaign.statColumns = [.maximum, .minimum, .note]
        #expect(ana.line(for: hp) == StatLine(entry: .number(40), maximum: 31, minimum: 5, note: "Cursed"))
    }

    @Test func typingAMaximumShowsItsColumn() {
        let hp = campaign.addStat(named: "HP")
        campaign.statColumns = []
        ana.setLine(line("15"), for: hp)
        #expect(campaign.statColumns.isEmpty)
        ana.setLine(line("24/31"), for: hp)
        #expect(campaign.statColumns == .maximum)
        #expect(ana.line(for: hp).text == "24/31")
    }

    @Test func aNewCampaignHasAMaxColumn() { #expect(campaign.statColumns == .maximum) }

    @Test func aLimitCanComeBeforeTheValue() {
        let hp = campaign.addStat(named: "HP")
        hp.isShared = true
        ana.setLine(StatLine(maximum: 31), for: hp)
        #expect(ana.line(for: hp).maximum == 31)
        #expect(!page(for: ana).contains("HP"), "nothing to show until there is a value")
    }

    // MARK: Keeping them

    @Test func eachPlayerHasTheirOwnValue() throws {
        let hp = campaign.addStat(named: "HP")
        ana.setLine(line("24/31"), for: hp)
        ana.setLine(line("20/31"), for: hp)
        #expect(ana.line(for: hp).text == "20/31")
        #expect(!ben.line(for: hp).isTracked)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 1)

        ana.setLine(StatLine(), for: hp)
        #expect(!ana.line(for: hp).isTracked)
        try context.save()
        ana.setLine(line("9"), for: hp)
        #expect(ana.line(for: hp).text == "9")
    }

    @Test func undoPutsAValueBack() async throws {
        let hp = campaign.addStat(named: "HP")
        ana.setLine(line("24/31"), for: hp)
        try context.save()
        context.undoManager?.removeAllActions()
        context.performUndoable("Change HP") { ana.setLine(line("3/31"), for: hp) }
        context.undoManager?.undo()
        #expect(ana.line(for: hp).text == "24/31")

        try await Task.sleep(for: .milliseconds(50))
        context.performUndoable("Change HP") { ana.setLine(StatLine(), for: hp) }
        #expect(!ana.line(for: hp).isTracked)
        try await Task.sleep(for: .milliseconds(50))
        context.undoManager?.undo()
        #expect(ana.line(for: hp).text == "24/31")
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
        for player in [ana, ben] { for stat in [hp, ac] { player.setLine(line("10"), for: stat) } }
        try context.save()
        context.delete(hp)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 2)
        #expect(ana.line(for: ac).text == "10")
        context.delete(ana)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<StatValue>()) == 1)
    }

    // MARK: Who sees them

    @Test func playersSeeTheirOwnStatsOnlyWhenShown() {
        let (hp, doom) = (campaign.addStat(named: "Vigour"), campaign.addStat(named: "Corruption"))
        ana.setLine(line("24/31"), for: hp)
        ben.setLine(line("17/19"), for: hp)
        ana.setLine(line("Marked"), for: doom)
        for hidden in ["Vigour", "24/31", "Corruption", "Marked"] { #expect(!page(for: ana).contains(hidden)) }

        hp.isShared = true
        #expect(page(for: ana).contains("Vigour"))
        #expect(page(for: ana).contains("24/31"))
        #expect(page(for: ben).contains("17/19"))
        #expect(!page(for: ben).contains("24/31"))
        for hidden in ["17/19", "Corruption", "Marked"] { #expect(!page(for: ana).contains(hidden)) }
    }

    @Test func theMinimumAndTheNoteStayWithTheGM() {
        let hp = campaign.addStat(named: "Vigour")
        hp.isShared = true
        campaign.statColumns = [.maximum, .minimum, .note]
        ana.setLine(StatLine(entry: .number(24), maximum: 31, minimum: -7777, note: "Secretly cursed"), for: hp)
        #expect(page(for: ana).contains("24/31"))
        for hidden in ["7777", "cursed"] { #expect(!page(for: ana).contains(hidden)) }
    }

    @Test func aStatNobodyTracksForAPlayerIsNotNamed() {
        let hp = campaign.addStat(named: "Vigour")
        hp.isShared = true
        ana.setLine(line("24/31"), for: hp)
        #expect(!page(for: ben).contains("Vigour"))
        #expect(!page(for: ben).contains("Your stats"))
    }

    @Test func statsAreTextOnThePage() {
        let hp = campaign.addStat(named: "<b>HP</b>")
        hp.isShared = true
        ana.setLine(line("<script>1</script>"), for: hp)
        #expect(!page(for: ana).contains("<b>HP"))
        #expect(!page(for: ana).contains("<script>1"))
        #expect(page(for: ana).contains("&lt;script&gt;1"))
    }
}
