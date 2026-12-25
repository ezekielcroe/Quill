import Foundation
import SwiftData

// MARK: - Shareable

enum ShareItemKind: String, Codable {
    case entity, thread, event, clock, mechanic, handout
}

/// Something a GM can share with players. Change its audience through
/// `ShareService`, which keeps the record of who was shown what.
protocol Shareable: AnyObject {
    var id: UUID { get }
    var name: String { get }
    var audience: Audience { get set }
    var shareKind: ShareItemKind { get }
    /// What players can see separately. Entities add one part per section.
    var shareParts: [SharePart] { get }
    func touch()
}

struct SharePart {
    let kind: ShareItemKind
    let itemID: UUID
    /// The trait group, when this part is a section of an entity.
    var sectionID: UUID?
    let name: String
    let audience: Audience
}

extension Shareable {
    var shareParts: [SharePart] {
        [SharePart(kind: shareKind, itemID: id, name: name, audience: audience)]
    }
    func touch() {}
}

extension StoryThread: Shareable { var shareKind: ShareItemKind { .thread } }
extension CalendarEvent: Shareable { var shareKind: ShareItemKind { .event } }
extension ProgressClock: Shareable { var shareKind: ShareItemKind { .clock } }
extension ResolutionMechanic: Shareable { var shareKind: ShareItemKind { .mechanic } }
extension Handout: Shareable { var shareKind: ShareItemKind { .handout } }

extension EntityInstance: Shareable {
    var shareKind: ShareItemKind { .entity }

    var shareParts: [SharePart] {
        let sections = (entityType?.orderedTraitGroups ?? []).map { group in
            SharePart(kind: .entity, itemID: id, sectionID: group.id,
                      name: "\(name): \(group.name)",
                      audience: audience.intersection(sectionAudience(for: group)))
        }
        return [SharePart(kind: .entity, itemID: id, name: name, audience: audience)] + sections
    }
}

// MARK: - Handout

/// A note, clue, letter or picture made to be shown to players. It can
/// belong to one entity, thread or event, or stand alone.
@Model
final class Handout {
    var id: UUID = UUID()
    var name: String = ""
    var text: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var audienceData: Data?

    /// A JPEG made by `ImageImport`, never the original file. Set it with
    /// `setImage`, which keeps the size in step.
    @Attribute(.externalStorage)
    private(set) var imageData: Data?
    /// In pixels, so pages can reserve the space before the picture loads.
    private(set) var imageWidth: Int = 0
    private(set) var imageHeight: Int = 0

    var hasImage: Bool { imageWidth > 0 }

    var campaign: Campaign?
    var entity: EntityInstance?
    var thread: StoryThread?
    var event: CalendarEvent?

    enum Owner {
        case entity(EntityInstance)
        case thread(StoryThread)
        case event(CalendarEvent)

        var name: String {
            switch self {
            case .entity(let entity): entity.name
            case .thread(let thread): thread.name
            case .event(let event): event.name
            }
        }

        var id: UUID {
            switch self {
            case .entity(let entity): entity.id
            case .thread(let thread): thread.id
            case .event(let event): event.id
            }
        }
    }

    var owner: Owner? {
        get {
            if let entity { return .entity(entity) }
            if let thread { return .thread(thread) }
            if let event { return .event(event) }
            return nil
        }
        set {
            entity = nil
            thread = nil
            event = nil
            switch newValue {
            case .entity(let new): entity = new
            case .thread(let new): thread = new
            case .event(let new): event = new
            case nil: break
            }
        }
    }

    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    func touch() { modifiedAt = Date() }

    func setImage(_ jpeg: Data?) {
        let size = jpeg.flatMap(ImageImport.pixelSize)
        imageData = size == nil ? nil : jpeg
        imageWidth = size?.width ?? 0
        imageHeight = size?.height ?? 0
    }

    init(name: String, text: String = "") {
        self.id = UUID()
        self.name = name
        self.text = text
        self.createdAt = Date()
        self.modifiedAt = Date()
    }
}

extension Handout: Archivable {}

// MARK: - Share Record

/// One line of the sharing history: what was shared or taken back, with
/// whom, and when. The name is a copy, so the history still reads correctly
/// after the item is renamed or deleted.
@Model
final class ShareRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = ShareItemKind.handout.rawValue
    var itemID: UUID = UUID()
    var sectionID: UUID?
    var itemName: String = ""
    var isTakenBack: Bool = false
    var audienceData: Data?

    var campaign: Campaign?

    var kind: ShareItemKind? { ShareItemKind(rawValue: kindRaw) }

    /// The players this line is about, which may be fewer than everyone who
    /// can see the item.
    var audience: Audience { Audience.from(audienceData) }

    init(part: SharePart, audience: Audience, isTakenBack: Bool) {
        self.id = UUID()
        self.date = Date()
        self.kindRaw = part.kind.rawValue
        self.itemID = part.itemID
        self.sectionID = part.sectionID
        self.itemName = part.name
        self.isTakenBack = isTakenBack
        self.audienceData = audience.toData()
    }
}
