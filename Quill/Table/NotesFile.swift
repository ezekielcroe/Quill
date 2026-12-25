import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// One player's notes as a single web page file, for the GM to send. The
/// page is only made once the GM picks where to send it.
nonisolated struct NotesFile: Transferable {
    let name: String
    let page: @MainActor @Sendable () -> String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .html) { file in
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: file.name)
            try Data(await file.page().utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

extension NotesFile {
    @MainActor
    init(campaign: Campaign, player: Player) {
        name = PlayerPage.fileName(campaign: campaign.name, player: player.name)
        page = { PlayerPage.saved(campaign: campaign, player: player) }
    }
}
