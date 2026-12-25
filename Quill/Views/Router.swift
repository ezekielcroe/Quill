import Foundation
import SwiftUI

// MARK: - Destination

/// Every navigable screen in the GM workspace. One enum serves both size
/// classes: regular width renders `root` as sidebar selection and `path`
/// in the detail column; compact width renders the same `path` in a single
/// stack. This replaces the parallel SidebarDestination/CompactDestination
/// systems whose duplicated views diverged.
enum Destination: Hashable, Identifiable {
    case dashboard
    case entities(typeID: UUID?)       // nil = all types
    case entity(id: UUID)
    case threads
    case thread(id: UUID)
    case calendar
    case event(id: UUID)
    case clocks
    case schema                        // trait groups + entity types overview
    case traitGroup(id: UUID)
    case entityType(id: UUID)
    case mechanics
    case handouts
    case handout(id: UUID)
    case roster
    case session                       // hosting
    case shareHistory
    case settings

    var id: Self { self }

    /// Sidebar-eligible roots (things that appear as sections).
    static func sidebarItems(for campaign: Campaign) -> [Destination] {
        [.dashboard, .handouts, .entities(typeID: nil), .threads, .calendar, .clocks,
         .schema, .mechanics, .roster, .session, .shareHistory, .settings]
    }

    var label: String {
        switch self {
        case .dashboard: "Dashboard"
        case .entities(nil): "Entities"
        case .entities: "Entities"
        case .entity: "Entity"
        case .threads: "Threads"
        case .thread: "Thread"
        case .calendar: "Calendar"
        case .event: "Event"
        case .clocks: "Clocks"
        case .schema: "Schema"
        case .traitGroup: "Trait Group"
        case .entityType: "Entity Type"
        case .mechanics: "Mechanics"
        case .handouts: "Handouts"
        case .handout: "Handout"
        case .roster: "Players"
        case .session: "Session"
        case .shareHistory: "Sharing History"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .entities, .entity: "person.text.rectangle"
        case .threads, .thread: "point.topleft.down.to.point.bottomright.curvepath"
        case .calendar, .event: "calendar"
        case .clocks: "circle.dotted.circle"
        case .schema, .traitGroup, .entityType: "list.bullet.rectangle"
        case .mechanics: "dice"
        case .handouts, .handout: "doc.text.image"
        case .roster: "person.2"
        case .session: "antenna.radiowaves.left.and.right"
        case .shareHistory: "clock.arrow.circlepath"
        case .settings: "gearshape"
        }
    }
}

// MARK: - Router

/// One router, one path. Programmatic navigation (quick switcher, inline
/// entity links, dashboard shortcuts) works identically in both size
/// classes because both render the same state — no more methods that only
/// mutated regular-width selection, and no asyncAfter selection hacks.
@Observable
final class Router {
    /// Sidebar selection in regular width; implicit stack root in compact.
    var root: Destination = .dashboard
    /// Drill-down stack, shared by both layouts.
    var path: [Destination] = []

    func navigate(to destination: Destination) {
        path.append(destination)
    }

    func setRoot(_ destination: Destination) {
        root = destination
        path = []
    }

    /// Jump anywhere: roots become root selection, records push onto the
    /// matching root's stack. This is the quick-switcher entry point.
    func jump(to destination: Destination) {
        switch destination {
        case .entity: root = .entities(typeID: nil); path = [destination]
        case .thread: root = .threads; path = [destination]
        case .event: root = .calendar; path = [destination]
        case .handout: root = .handouts; path = [destination]
        case .traitGroup, .entityType: root = .schema; path = [destination]
        default: setRoot(destination)
        }
    }

    func pop() {
        if !path.isEmpty { path.removeLast() }
    }

    func popToRoot() {
        path = []
    }
}
