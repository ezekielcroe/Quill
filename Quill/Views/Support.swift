import ImageIO
import SwiftUI
import SwiftData

// MARK: - Audience UI

struct AudienceBadge: View {
    let audience: Audience
    var text: String?

    var body: some View {
        // A Label would be restyled by forms and menus, which hides its text.
        HStack(spacing: 4) {
            Image(systemName: audience.iconName)
            Text(text ?? audience.displayName).lineLimit(1)
        }
        .font(.caption2)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(background, in: Capsule())
        .foregroundStyle(foreground)
        .accessibilityElement(children: .combine)
    }

    private var background: Color {
        switch audience.kind {
        case .gmOnly: .red.opacity(0.15)
        case .party: .green.opacity(0.15)
        case .players: .blue.opacity(0.15)
        }
    }

    private var foreground: Color {
        switch audience.kind {
        case .gmOnly: .red
        case .party: .green
        case .players: .blue
        }
    }
}

/// Audience editor: gmOnly / party / specific players from the roster.
struct AudiencePicker: View {
    @Binding var audience: Audience
    let players: [Player]

    var body: some View {
        Picker("Visibility", selection: kindBinding) {
            Label("GM Only", systemImage: "eye.slash").tag(AudienceKind.gmOnly)
            Label("Party", systemImage: "person.3").tag(AudienceKind.party)
            Label("Specific Players", systemImage: "person.badge.key").tag(AudienceKind.players)
        }
        if audience.kind == .players {
            ForEach(players.filter { !$0.isArchived }, id: \.id) { player in
                Toggle(isOn: playerBinding(player.id)) {
                    Label(player.name, systemImage: "person")
                }
            }
            if players.isEmpty {
                Text("No players in the roster yet. Add them under Players.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var kindBinding: Binding<AudienceKind> {
        Binding(
            get: { audience.kind },
            set: { audience = Audience(kind: $0, playerIDs: $0 == .players ? audience.playerIDs : []) }
        )
    }

    private func playerBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { audience.playerIDs.contains(id) },
            set: { included in
                var ids = audience.playerIDs
                if included { ids.insert(id) } else { ids.remove(id) }
                audience = .only(ids)
            }
        )
    }
}

// MARK: - Rows

/// A row that responds to taps across its full width. A plain button only
/// responds where its label draws something.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

// MARK: - Archive / Delete

/// The uniform destructive flow: archive is one tap; hard delete always
/// confirms and names what cascades.
struct ArchiveDeleteMenu: ViewModifier {
    let recordName: String
    let cascadeNote: String?
    let isArchived: Bool
    let onArchive: () -> Void
    let onDelete: () -> Void

    @State private var confirmingDelete = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button(isArchived ? "Unarchive" : "Archive", systemImage: "archivebox", action: onArchive)
                Button("Delete…", systemImage: "trash", role: .destructive) {
                    confirmingDelete = true
                }
            }
            .confirmationDialog(
                "Delete \(recordName)?",
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive, action: onDelete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(cascadeNote ?? "This cannot be undone from the archive.")
            }
    }
}

extension View {
    func archiveDeleteMenu(
        recordName: String,
        cascadeNote: String? = nil,
        isArchived: Bool,
        onArchive: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) -> some View {
        modifier(ArchiveDeleteMenu(
            recordName: recordName, cascadeNote: cascadeNote,
            isArchived: isArchived, onArchive: onArchive, onDelete: onDelete
        ))
    }
}

// MARK: - Clock Face

struct ClockFace: View {
    let clock: ProgressClock
    var size: CGFloat = 64

    var body: some View {
        ZStack {
            ForEach(0..<clock.totalSegments, id: \.self) { index in
                segment(at: index)
            }
        }
        .frame(width: size, height: size)
    }

    private func segment(at index: Int) -> some View {
        let total = Double(clock.totalSegments)
        let start = Angle(degrees: 360 / total * Double(index) - 90)
        let end = Angle(degrees: 360 / total * Double(index + 1) - 90)
        let fill = clock.fillType(at: index)

        return SegmentShape(start: start, end: end)
            .fill(fillColor(fill))
            .overlay(SegmentShape(start: start, end: end).stroke(.secondary.opacity(0.5), lineWidth: 1))
    }

    private func fillColor(_ fill: SegmentFill?) -> Color {
        switch fill {
        case .success: .green.opacity(0.8)
        case .failure: .red.opacity(0.8)
        case nil: .clear
        }
    }

    private struct SegmentShape: Shape {
        let start: Angle
        let end: Angle

        func path(in rect: CGRect) -> Path {
            var path = Path()
            let center = CGPoint(x: rect.midX, y: rect.midY)
            path.move(to: center)
            path.addArc(center: center, radius: rect.width / 2,
                        startAngle: start, endAngle: end, clockwise: false)
            path.closeSubpath()
            return path
        }
    }
}

// MARK: - Rich Text Display

/// Renders a token string with tappable entity links routed through the
/// shared Router — an inline link navigates identically on every platform.
struct RichTextDisplay: View {
    let source: String
    let campaign: Campaign
    @Environment(Router.self) private var router

    var body: some View {
        segments.reduce(Text("")) { accumulated, piece in
            accumulated + piece
        }
        .environment(\.openURL, OpenURLAction { url in
            if url.scheme == "quill", url.host() == "entity",
               let id = UUID(uuidString: url.lastPathComponent) {
                router.jump(to: .entity(id: id))
                return .handled
            }
            return .systemAction
        })
    }

    private var segments: [Text] {
        RichTextLinks.parse(source).map { segment in
            switch segment {
            case .text(let s):
                return Text(s)
            case .entityLink(let id, let alias):
                let name = alias
                    ?? campaign.allEntityInstances.first { $0.id == id }?.name
                    ?? "(unknown)"
                var text = Text(name).foregroundStyle(Color.accentColor).underline()
                if let url = URL(string: "quill://entity/\(id.uuidString)") {
                    text = Text(.init("[\(name)](\(url.absoluteString))"))
                }
                return text
            }
        }
    }
}

extension Image {
    init?(imageData: Data, label: String) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(image, scale: 1, label: Text(label))
    }
}

// MARK: - Empty state

struct EmptyHint: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        }
    }
}
