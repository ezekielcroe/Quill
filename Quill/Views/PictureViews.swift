import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Choosing one

enum PictureSource {
    case photos, files
}

/// How far a chosen picture has come.
enum PictureStatus {
    case idle, loading, failed
}

/// The two ways to choose a picture, for a menu or a list.
struct PictureButtons: View {
    @Binding var source: PictureSource?

    var body: some View {
        Button("Choose from Photos", systemImage: "photo.on.rectangle") { source = .photos }
        Button("Choose File", systemImage: "folder") { source = .files }
    }
}

struct PictureStatusLabel: View {
    let status: PictureStatus

    var body: some View {
        switch status {
        case .idle: EmptyView()
        case .loading: ProgressView("Preparing picture…")
        case .failed:
            Label("That picture couldn't be opened. Try a JPEG, PNG or HEIC file.", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.red)
        }
    }
}

extension View {
    /// Opens Photos or Files when a source is set, and hands over the chosen
    /// picture ready for use.
    func picturePicker(source: Binding<PictureSource?>, status: Binding<PictureStatus>,
                       onPick: @escaping (Data) -> Void) -> some View {
        modifier(PicturePicker(source: source, status: status, onPick: onPick))
    }
}

private struct PicturePicker: ViewModifier {
    @Binding var source: PictureSource?
    @Binding var status: PictureStatus
    let onPick: (Data) -> Void

    @State private var photo: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: isChoosing(from: .photos), selection: $photo, matching: .images)
            .fileImporter(isPresented: isChoosing(from: .files), allowedContentTypes: [.image]) { result in
                guard case .success(let url) = result else { return }
                Task { await load { try readFile(at: url) } }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                photo = nil
                Task { await load { try await item.loadTransferable(type: Data.self) } }
            }
    }

    private func isChoosing(from option: PictureSource) -> Binding<Bool> {
        Binding(get: { source == option }, set: { if !$0, source == option { source = nil } })
    }

    private func readFile(at url: URL) throws -> Data {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    private func load(_ read: () async throws -> Data?) async {
        status = .loading
        guard let original = try? await read(),
              let jpeg = await Task.detached(operation: { ImageImport.jpeg(from: original) }).value
        else {
            status = .failed
            return
        }
        status = .idle
        onPick(jpeg)
    }
}

// MARK: - Showing one

/// The picture on a record, with the controls to change it.
struct PictureSection<Item: Pictured & PersistentModel>: View {
    let item: Item
    let name: String

    @Environment(\.modelContext) private var modelContext
    @State private var source: PictureSource?
    @State private var status = PictureStatus.idle

    var body: some View {
        Section("Picture") {
            if let data = item.imageData, let image = Image(imageData: data, label: name) {
                image.resizable().scaledToFit().frame(maxHeight: 320)
            }
            PictureButtons(source: $source)
            if item.hasImage {
                Button("Remove Picture", systemImage: "trash", role: .destructive) { setImage(nil) }
            }
            PictureStatusLabel(status: status)
        }
        .picturePicker(source: $source, status: $status, onPick: setImage)
    }

    private func setImage(_ data: Data?) {
        modelContext.performUndoable(data == nil ? "Remove Picture" : "Add Picture") {
            item.setImage(data)
            item.touch()
        }
    }
}

/// A small version of a picture, cut to its frame. Shrinking happens in the
/// background, so long lists stay smooth.
struct Thumbnail: View {
    let data: Data?
    var size = CGSize(width: 44, height: 44)
    /// Across the top of a card, which has its own corners.
    var isBanner = false

    @State private var image: Image?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay { image?.resizable().scaledToFill() }
            .frame(maxWidth: isBanner ? .infinity : size.width)
            .frame(height: size.height)
            .clipShape(.rect(cornerRadius: isBanner ? 0 : 6))
            .accessibilityHidden(true)
            .task(id: data) {
                guard let data else { return image = nil }
                let pixels = Int(max(size.width, size.height) * 3)
                let small = await Task.detached { ImageImport.jpeg(from: data, maxPixels: pixels) }.value
                image = small.flatMap { Image(imageData: $0, label: "") }
            }
    }
}
