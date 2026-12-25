import Foundation

/// Something the GM can put away without deleting it.
protocol Archivable: AnyObject {
    var isArchived: Bool { get set }
}

/// Something the GM can label with tags.
protocol Taggable: AnyObject {
    var tags: [Tag]? { get set }
}

/// Something the GM can share with players: an event, thread, track or
/// handout. Change its audience through `ShareService`, which keeps the
/// record of who was shown what.
protocol Shareable: Archivable {
    var id: UUID { get }
    var name: String { get set }
    var text: String { get set }
    var modifiedAt: Date { get set }
    var audienceData: Data? { get set }
    var campaign: Campaign? { get set }
    /// The ideas in the bank behind it. Players never see these.
    var notes: [Note]? { get set }
}

extension Shareable {
    var audience: Audience {
        get { Audience.from(audienceData) }
        set { audienceData = newValue.toData() }
    }

    func touch() { modifiedAt = .now }
}

/// Something that can hold one picture. Set it with `setImage`, which keeps
/// the size in step.
protocol Pictured: AnyObject {
    /// A JPEG made by `ImageImport`, never the original file.
    var imageData: Data? { get set }
    /// In pixels, so pages can reserve the space before the picture loads.
    var imageWidth: Int { get set }
    var imageHeight: Int { get set }
    func touch()
}

extension Pictured {
    var hasImage: Bool { imageWidth > 0 }

    func setImage(_ jpeg: Data?) {
        let size = jpeg.flatMap(ImageImport.pixelSize)
        imageData = size == nil ? nil : jpeg
        imageWidth = size?.width ?? 0
        imageHeight = size?.height ?? 0
    }
}
