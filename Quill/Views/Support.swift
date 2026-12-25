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

/// A square that moves something up or down, such as a track or a stat.
/// Holding it down keeps going.
struct StepButton: View {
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
            .tapTarget()
            .background(.quaternary.opacity(configuration.isPressed ? 1 : 0.6), in: .rect(cornerRadius: 8))
            .foregroundStyle(isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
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

// MARK: - Naming

/// Asks for a name, which is all a new thing needs.
struct NameSheet: View {
    let title: String
    let onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var isFocused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .focused($isFocused)
                    .onSubmit(create)
            }
            .formStyle(.grouped)
            .navigationTitle(title)
            .onAppear { isFocused = true }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: create).disabled(trimmed.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.medium])
        #else
        .frame(minWidth: 340, minHeight: 160)
        #endif
    }

    private func create() {
        guard !trimmed.isEmpty else { return }
        dismiss()
        onCreate(trimmed)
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
            .background(.background, in: .rect(cornerRadius: 12))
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
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            actions
        }
    }
}

extension EmptyHint where Actions == EmptyView {
    init(icon: String, title: String, message: String) {
        self.init(icon: icon, title: title, message: message) {}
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
