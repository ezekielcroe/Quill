import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import Quill

/// Where things go on screens of every shape, and around the bend of an
/// iPhone Duo.
@MainActor
@Suite("Layout")
struct LayoutTests {
    /// An iPhone Duo on its side, bent like a book.
    private let book = Fold(strip: CGRect(x: 455, y: 0, width: 40, height: 669))
    /// The same phone upright, bent like a laptop.
    private let laptop = Fold(strip: CGRect(x: 0, y: 455, width: 669, height: 40))

    // MARK: Columns

    @Test func columnsShareTheWidthEvenly() {
        let columns = ColumnPlan(width: 1000, narrowest: 300, spacing: 20).columns
        #expect(columns.count == 3)
        #expect(columns.map(\.width) == [320, 320, 320])
        #expect(columns.last.map { $0.x + $0.width } == 1000)
        #expect(ColumnPlan(width: 1000, narrowest: 300, spacing: 20, most: 2).columns.count == 2)
    }

    @Test func thereIsAlwaysOneColumn() {
        #expect(ColumnPlan(width: 200, narrowest: 300, spacing: 20).columns == [.init(x: 0, width: 200)])
        #expect(ColumnPlan(width: 0, narrowest: 300, spacing: 20).columns.map(\.width) == [0])
    }

    @Test(arguments: [100.0, 164, 296, 360])
    func noColumnCrossesAnUprightFold(narrowest: CGFloat) {
        let columns = ColumnPlan(width: 860, narrowest: narrowest, spacing: 20, fold: book).columns
        #expect(columns.count.isMultiple(of: 2))
        #expect(columns.allSatisfy { $0.x + $0.width <= book.strip.minX || $0.x >= book.strip.maxX })
    }

    @Test func aFoldOutsideTheColumnsChangesNothing() {
        let flat = ColumnPlan(width: 860, narrowest: 300, spacing: 20)
        let edge = Fold(strip: CGRect(x: 10, y: 0, width: 40, height: 669))
        #expect(ColumnPlan(width: 860, narrowest: 300, spacing: 20, fold: edge) == flat)
        #expect(ColumnPlan(width: 860, narrowest: 300, spacing: 20, fold: laptop) == flat)
    }

    // MARK: Two panes

    private func frames(_ panes: TwoPanes, in size: CGSize) -> [CGRect] { panes.frames(in: size) { 300 } }

    @Test func panesSitSideBySideWhenThereIsRoom() {
        let panes = TwoPanes(narrowest: 320, share: 0.4, gap: 20)
        let size = CGSize(width: 1000, height: 600)
        #expect(panes.isSideBySide(in: size))
        #expect(frames(panes, in: size) == [CGRect(x: 0, y: 0, width: 390, height: 600), CGRect(x: 410, y: 0, width: 590, height: 600)])
    }

    @Test func panesStackWhenThereIsNot() {
        let panes = TwoPanes(narrowest: 320)
        let size = CGSize(width: 400, height: 800)
        #expect(!panes.isSideBySide(in: size))
        #expect(frames(panes, in: size) == [CGRect(x: 0, y: 0, width: 400, height: 300), CGRect(x: 0, y: 300, width: 400, height: 500)])
    }

    @Test func aFoldAlwaysFallsBetweenThePanes() {
        let wide = CGSize(width: 860, height: 669), tall = CGSize(width: 669, height: 860)
        #expect(frames(TwoPanes(fold: book), in: wide).map(\.minX) == [0, 495])
        #expect(frames(TwoPanes(fold: book), in: wide).first?.maxX == 455)
        // Wide enough for both side by side, but the bend decides.
        #expect(!TwoPanes(fold: laptop).isSideBySide(in: tall))
        #expect(frames(TwoPanes(fold: laptop), in: tall).map(\.minY) == [0, 495])
        #expect(frames(TwoPanes(fold: laptop), in: tall).first?.maxY == 455)
    }

    // MARK: Month

    @Test func everyDayOfAMonthHasItsWeekday() throws {
        let math = CalendarPlan.earth(2026).math
        // January 2026 started on a Thursday.
        let weeks = MonthPlan(month: CalendarComponents(year: 2026, monthIndex: 0, day: 1), math: math).weeks
        #expect(weeks.allSatisfy { $0.count == 7 })
        let days = weeks.joined().compactMap(\.self)
        #expect(days.count == 31)
        for week in weeks {
            for (column, day) in week.enumerated() { if let day { #expect(math.weekdayIndex(forEpochDay: day) == column) } }
        }
    }

    @Test func overlappingEventsKeepLinesOfTheirOwn() {
        let (fair, storm, rite, feast) = (UUID(), UUID(), UUID(), UUID())
        let lanes = MonthPlan.lanes(for: [(feast, 9...9), (rite, 6...6), (storm, 5...7), (fair, 5...8)])
        #expect(lanes == [fair: 0, storm: 1, rite: 2, feast: 0])
    }

    // MARK: Names

    @Test func initialsGrowWhenTwoPlayersShareALetter() throws {
        let context = try TestStore.context()
        let campaign = Campaign(name: "Ironvale")
        context.insert(campaign)
        let players = ["Ana", "ben", "Bea", " "].map { Player(name: $0) }
        for player in players { context.insert(player); player.campaign = campaign }
        #expect(players.map(campaign.initials) == ["A", "Be", "Be", "?"])
    }

    // MARK: Closing an iPhone Duo

    @Test func reopeningGoesBackToTheSameScreen() {
        let router = Router(), event = Destination.event(UUID())
        router.root = .calendar
        router.path = [event]
        router.leaveForBank()
        #expect(router.root == .bank && router.path.isEmpty)
        router.comeBack()
        #expect(router.root == .calendar && router.path == [event])
    }

    @Test func aNoteOpenedWhileClosedStaysOpen() {
        let router = Router(), note = Destination.note(UUID())
        router.leaveForBank()
        router.open(note)
        router.comeBack()
        #expect(router.root == .bank && router.path == [note])
    }

    @Test func closingOnTheBankKeepsOnlyNotes() {
        let router = Router(), note = Destination.note(UUID())
        router.root = .bank
        router.path = [note, .thread(UUID())]
        router.leaveForBank()
        #expect(router.path == [note])
        router.comeBack()
        #expect(router.root == .bank && router.path == [note])
    }

    /// An empty New Note would otherwise cover the Table on reopening.
    @Test func addingTheNoteWhileClosedClosesItsSheet() {
        let router = Router()
        router.isWritingNote = true
        router.draftPicture = Data([1])
        router.draftTagIDs = [UUID()]
        router.leaveForBank()
        #expect(router.isWritingNote && router.draftPicture != nil, "Until it is added, the note stays as it was")
        router.finishDraft()
        router.comeBack()
        #expect(router.root == .table && !router.isWritingNote)
        #expect(router.draftPicture == nil && router.draftTagIDs.isEmpty)
    }

    // MARK: Moon

    @Test func theMoonsAgeFollowsItsPhase() {
        let moon = Moon(name: "Moon", cycle: 28, newMoon: 0.5)
        #expect(moon.age(on: 0) == 0)
        #expect(moon.age(on: 7) == 0.25)
        #expect(moon.age(on: 14) == 0.5)
        #expect(moon.age(on: -7) == 0.75)
    }
}
