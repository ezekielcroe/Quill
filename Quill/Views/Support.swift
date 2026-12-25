import Accessibility
import ImageIO
import SwiftUI

// MARK: - Rows

/// A row that responds to taps across its full width. A plain button only
/// responds where its label draws something.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RowTapShape())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// The row itself, and enough above and below a one-line row for a fingertip.
private struct RowTapShape: Shape {
    func path(in rect: CGRect) -> Path {
        #if os(iOS)
        Path(rect.insetBy(dx: 0, dy: min((rect.height - 44) / 2, 0)))
        #else
        Path(rect)
        #endif
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

/// What a row says about something, which opens it when tapped. The arrow goes
/// at the end of what can be tapped, so before any controls the row has.
///
/// A button, because a NavigationLink to a screen that is already open stays
/// highlighted.
struct RowLink<Label: View>: View {
    let destination: Destination
    @ViewBuilder let label: Label

    @Environment(Router.self) private var router

    init(to destination: Destination, @ViewBuilder label: () -> Label) {
        self.destination = destination
        self.label = label()
    }

    var body: some View {
        Button { router.open(destination) } label: {
            HStack(spacing: 12) {
                label
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.row)
    }
}

extension View {
    /// The main button on a card. White text needs a deeper purple behind it
    /// than the accent has in Dark Mode.
    func filledButton() -> some View {
        buttonStyle(.borderedProminent).tint(Color.accentFill)
    }
}

/// Moves something up or down, such as a track or a stat. Holding it down
/// keeps going. It has no box, because a screen can hold dozens of them.
struct StepButton: View {
    /// How wide it is, for what has to line up with it.
    #if os(iOS)
    static let width: CGFloat = 44
    #else
    static let width: CGFloat = 28
    #endif

    let title: String
    let systemImage: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.step)
            .buttonRepeatBehavior(.enabled)
            .disabled(!isEnabled)
    }
}

struct StepButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .frame(minWidth: 28, minHeight: 28)
            .background(.quaternary.opacity(configuration.isPressed ? 1 : 0), in: .circle)
            .tapTarget()
            .foregroundStyle(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
    }
}

extension ButtonStyle where Self == StepButtonStyle {
    static var step: StepButtonStyle { StepButtonStyle() }
}

extension View {
    /// Room for a fingertip. A pointer needs less.
    func tapTarget() -> some View {
        #if os(iOS)
        frame(minWidth: 44, minHeight: 44).contentShape(.rect)
        #else
        contentShape(.rect)
        #endif
    }

    /// Room for a fingertip without making a one-line row taller.
    func rowTapTarget() -> some View { tapTarget().frame(height: 24) }

    /// A menu shown as an icon at the end of a row.
    func rowMenu() -> some View {
        labelStyle(.iconOnly)
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .rowTapTarget()
    }
}

// MARK: - Saying what happened

/// A line about what was just done, with the way to it.
struct Notice: Equatable {
    let text: String
    let destination: Destination

    static func shared(_ item: any Shareable, in campaign: Campaign) -> Notice {
        Notice(text: "Shared with \(item.audience.names(in: campaign)): “\(item.name)”", destination: .record(item))
    }
}

extension View {
    /// Shows a notice at the bottom until it is closed or replaced. It can
    /// also leave by itself, where the screen shows the same thing anyway.
    func notice(_ notice: Binding<Notice?>, closesItself: Bool = false) -> some View {
        modifier(NoticeBar(notice: notice, closesItself: closesItself))
    }

    /// The frame of a one-line bar that sits over the top or bottom of a screen.
    func barFrame() -> some View {
        padding(.leading, 16)
            .padding(.trailing, 8)
            .padding(.vertical, 4)
            .frame(minHeight: 52)
            .background(.panel, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(.separator) }
            .padding(.horizontal, 16)
    }
}

private struct NoticeBar: ViewModifier {
    @Binding var notice: Notice?
    let closesItself: Bool

    @Environment(Router.self) private var router
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn

    func body(content: Content) -> some View {
        content
            // Room for the bar is always there, so nothing moves under the
            // GM's finger when it comes or goes.
            .contentMargins(.bottom, 84, for: .scrollContent)
            .overlay(alignment: .bottom) {
                if let notice {
                    HStack(spacing: 12) {
                        Text(notice.text).lineLimit(2)
                        Spacer()
                        Button("Open") {
                            self.notice = nil
                            router.open(notice.destination)
                        }
                        Button("Close", systemImage: "xmark") { self.notice = nil }
                            .labelStyle(.iconOnly)
                            .tapTarget()
                    }
                    .buttonStyle(.borderless)
                    .barFrame()
                    .padding(.vertical, 16)
                }
            }
            .onChange(of: notice) { _, notice in
                if let notice { AccessibilityNotification.Announcement(notice.text).post() }
            }
            .task(id: notice) {
                guard closesItself, notice != nil, !isVoiceOverOn else { return }
                try? await Task.sleep(for: .seconds(8))
                if !Task.isCancelled { notice = nil }
            }
    }
}

// MARK: - Empty and missing

struct EmptyHint<Actions: View>: View {
    let icon: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            VStack(spacing: 16) {
                DieMark(systemImage: icon)
                Text(title).font(.title3.weight(.semibold))
            }
        } description: {
            Text(message)
        } actions: {
            actions
        }
        // A row on the Mac would put it to the left.
        .frame(maxWidth: .infinity)
    }
}

/// The die on the app's icon, holding a picture of what is missing.
private struct DieMark: View {
    let systemImage: String

    var body: some View {
        ZStack {
            Polygon(sides: 6).stroke(style: .rounded(1.5))
            Polygon(sides: 3).inset(by: 17).stroke(style: .rounded(1.5)).opacity(0.35)
            Image(systemName: systemImage).font(.title2).padding(8).background(.page, in: .circle)
        }
        .foregroundStyle(Color.accent)
        .frame(width: 88, height: 88)
        .accessibilityHidden(true)
    }
}

extension EmptyHint where Actions == EmptyView {
    init(icon: String, title: String, message: String) {
        self.init(icon: icon, title: title, message: message) {}
    }
}

/// Lists what is archived too, from the toolbar of a list.
struct ShowArchivedItem: ToolbarContent {
    @Binding var isOn: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .secondaryAction) {
            Toggle("Show Archived", systemImage: "archivebox", isOn: $isOn)
        }
    }
}

/// For a list that only looks empty.
struct AllArchivedHint: View {
    let onShow: () -> Void

    var body: some View {
        EmptyHint(icon: "archivebox", title: "Everything here is archived",
                  message: "Open an archived item to read or restore it.") {
            Button("Show Archived", action: onShow)
        }
    }
}

// MARK: - Pictures

extension Image {
    init?(imageData: Data, label: String) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        self.init(image, scale: 1, label: Text(label))
    }
}
