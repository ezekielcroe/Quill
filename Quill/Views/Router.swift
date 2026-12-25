import SwiftUI

/// Every screen in a campaign.
enum Destination: Hashable, Identifiable {
    // In the sidebar
    case table
    case bank
    case calendar
    case threads
    case handouts
    case players
    case settings

    // Opened from those
    case note(UUID)
    case event(UUID)
    case thread(UUID)
    case track(UUID)
    case handout(UUID)
    case shareHistory

    var id: Self { self }

    static let sidebar: [Destination] = [.table, .bank, .calendar, .threads, .handouts, .players, .settings]

    var label: String {
        switch self {
        case .table: "Table"
        case .bank: "Bank"
        case .calendar: "Calendar"
        case .threads: "Threads"
        case .handouts: "Handouts"
        case .players: "Players"
        case .settings: "Settings"
        case .note: "Note"
        case .event: "Event"
        case .thread: "Thread"
        case .track: "Track"
        case .handout: "Handout"
        case .shareHistory: "Sharing History"
        }
    }

    var systemImage: String {
        switch self {
        case .table: "rectangle.3.group"
        case .bank: "tray.full"
        case .note: "tray"
        case .calendar, .event: "calendar"
        case .threads, .thread: "point.topleft.down.to.point.bottomright.curvepath"
        case .track: "circle.dotted.circle"
        case .handouts, .handout: "doc.text.image"
        case .players: "person.2"
        case .settings: "gearshape"
        case .shareHistory: "clock.arrow.circlepath"
        }
    }

    /// The sidebar row a screen belongs under.
    var root: Destination {
        switch self {
        case .note: .bank
        case .event: .calendar
        case .thread, .track: .threads
        case .handout: .handouts
        case .shareHistory: .table
        default: self
        }
    }

    /// The screen of something the GM can share.
    static func record(_ item: any Shareable) -> Destination {
        switch item {
        case is CalendarEvent: .event(item.id)
        case is StoryThread: .thread(item.id)
        case is Track: .track(item.id)
        default: .handout(item.id)
        }
    }
}

/// Where the GM is in a campaign.
@Observable
final class Router {
    /// The sidebar selection. In a narrow window, nil means the sidebar
    /// itself is on screen. Choosing the same row again goes back to its
    /// first screen.
    var root: Destination? = .table {
        didSet {
            path = []
            waiting = nil
        }
    }
    /// What is open on top of it.
    var path: [Destination] = []
    /// What to open once its section is on screen.
    private var waiting: Destination?
    /// Where the GM was when an iPhone Duo closed on another section.
    private var placeBeforeClosing: (root: Destination?, path: [Destination])?

    // What goes with the idea being written, kept until it is added.
    var draftTagIDs: Set<UUID> = []
    var draftPicture: Data?

    // Sheets that open over any screen, from a button or the menu bar.
    var isFinding = false
    var isWritingNote = false
    /// Whether the sidebar is open beside the screen.
    var columns = NavigationSplitViewVisibility.automatic

    /// Opens a screen, or goes back to it if it is already open, so linked
    /// records don't pile up when the GM follows them in a circle.
    func open(_ destination: Destination) {
        if let index = path.firstIndex(of: destination) {
            path.removeSubrange((index + 1)...)
        } else {
            path.append(destination)
        }
    }

    func close() {
        if !path.isEmpty { path.removeLast() }
    }

    /// The idea is in the bank. Its sheet closes too, even one that is waiting
    /// for an iPhone Duo to open again.
    func finishDraft() {
        draftTagIDs = []
        draftPicture = nil
        isWritingNote = false
    }

    /// Goes anywhere, with the way back that the sidebar would give.
    func jump(to destination: Destination) {
        let isShowing = root == destination.root
        root = destination.root
        guard destination != destination.root else { return }
        // In a narrow window, SwiftUI empties `path` while a section slides
        // in, so a record in another section waits until it has.
        if isShowing { path = [destination] } else { waiting = destination }
    }

    /// An iPhone Duo is closing, which leaves only the bank. A note that is
    /// open stays open.
    func leaveForBank() {
        guard root != .bank else {
            path.removeAll { $0.root != .bank }
            return
        }
        placeBeforeClosing = (root, path)
        root = .bank
    }

    /// It is open again. The GM goes back to where they were, unless they
    /// opened a note in the meantime.
    func comeBack() {
        guard let place = placeBeforeClosing else { return }
        placeBeforeClosing = nil
        guard path.isEmpty else { return }
        root = place.root
        path = place.path
    }

    func sectionAppeared(_ section: Destination) {
        guard let waiting, waiting.root == section else { return }
        self.waiting = nil
        path = [waiting]
    }
}
