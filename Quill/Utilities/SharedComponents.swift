import SwiftUI
import SwiftData

// MARK: - Section Card (Redesigned)

/// A warm, journal-inspired card container used throughout the app for visual grouping.
/// Features generous padding, a subtle left accent bar, warm tonal background,
/// and soft shadow for depth.
struct SectionCard<Content: View>: View {
    let title: String?
    let icon: String?
    let accentColor: Color?
    let headerAccessory: AnyView?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme

    // MARK: - Initializers

    init(
        title: String? = nil,
        icon: String? = nil,
        accentColor: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.accentColor = accentColor
        self.headerAccessory = nil
        self.content = content
    }

    init<A: View>(
        title: String? = nil,
        icon: String? = nil,
        accentColor: Color? = nil,
        @ViewBuilder headerAccessory: () -> A,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.accentColor = accentColor
        self.headerAccessory = AnyView(headerAccessory())
        self.content = content
    }

    // MARK: - Body

    var body: some View {
        HStack(spacing: 0) {
            // Left accent bar
            if let accent = accentColor {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 3)
                    .padding(.vertical, 8)
            }

            VStack(alignment: .leading, spacing: 0) {
                // Header
                if let title {
                    HStack(spacing: 8) {
                        if let icon {
                            Image(systemName: icon)
                                .font(.caption)
                                .foregroundStyle(accentColor ?? .secondary)
                        }
                        Text(title)
                            .font(QuillTheme.cardHeaderFont)
                            .foregroundStyle(.primary.opacity(0.7))
                        Spacer()
                        if let headerAccessory {
                            headerAccessory
                        }
                    }
                    .padding(.horizontal, QuillTheme.cardPaddingH)
                    .padding(.top, QuillTheme.cardPaddingV)
                    .padding(.bottom, 10)
                }

                // Content
                content()
                    .padding(.horizontal, QuillTheme.cardPaddingH)
                    .padding(.bottom, QuillTheme.cardPaddingV)
                    .padding(.top, title == nil ? QuillTheme.cardPaddingV : 0)
            }
        }
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: QuillTheme.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: QuillTheme.cardRadius)
                .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
        )
        .quillCardShadow()
    }

    private var cardBackground: Color {
        colorScheme == .dark
            ? QuillTheme.parchmentDark
            : QuillTheme.parchment
    }
}

// MARK: - Property Row

/// A single property row inside a SectionCard.
/// Provides consistent vertical padding and an optional divider.
struct PropertyRow<Content: View>: View {
    let showDivider: Bool
    @ViewBuilder let content: () -> Content

    init(showDivider: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.showDivider = showDivider
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
                .padding(.vertical, QuillTheme.propertyRowPaddingV)
            if showDivider {
                Divider()
                    .opacity(0.5)
            }
        }
    }
}

// MARK: - Stat Pill

/// A compact label+value display used in entity list rows.
struct StatPill: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 3) {
            Text(label)
                .foregroundStyle(.secondary)
            Text(value)
                .fontWeight(.medium)
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.fill.tertiary)
        .clipShape(Capsule())
    }
}

// MARK: - Entity Type Badge

/// Displays an entity type's icon with its color, used in headers and rows.
struct EntityTypeBadge: View {
    let entityType: EntityType
    let size: CGFloat

    init(_ entityType: EntityType, size: CGFloat = 36) {
        self.entityType = entityType
        self.size = size
    }

    var body: some View {
        Image(systemName: entityType.iconName)
            .font(.system(size: size * 0.45))
            .foregroundStyle(Color(hex: entityType.colorHex))
            .frame(width: size, height: size)
            .background(Color(hex: entityType.colorHex).opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22))
    }
}

// MARK: - Visibility Badge

/// A small icon indicating visibility level for trait groups.
struct VisibilityBadge: View {
    let visibility: Visibility

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: visibility.iconName)
            Text(visibility.displayName)
        }
        .font(.caption2)
        .foregroundStyle(badgeColor)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(badgeColor.opacity(0.1))
        .clipShape(Capsule())
    }

    private var badgeColor: Color {
        switch visibility {
        case .private: .red
        case .gmOnly: .orange
        case .partyVisible: .green
        }
    }
}

// MARK: - Retired Badge

struct RetiredBadge: View {
    var body: some View {
        Text("Retired")
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.secondary.opacity(0.12))
            .clipShape(Capsule())
    }
}

// MARK: - Soft Validation Modifier

/// Displays an orange border and warning icon when a number value is outside soft bounds.
struct SoftValidationModifier: ViewModifier {
    let value: Double?
    let min: Double?
    let max: Double?

    private var isOutOfBounds: Bool {
        guard let value else { return false }
        if let min, value < min { return true }
        if let max, value > max { return true }
        return false
    }

    private var warningText: String {
        var parts: [String] = []
        if let min { parts.append("min \(Int(min))") }
        if let max { parts.append("max \(Int(max))") }
        return "Suggested range: " + parts.joined(separator: ", ")
    }

    func body(content: Content) -> some View {
        HStack(spacing: 4) {
            content
            if isOutOfBounds {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                    .help(warningText)
            }
        }
    }
}

extension View {
    func softValidation(value: Double?, min: Double?, max: Double?) -> some View {
        modifier(SoftValidationModifier(value: value, min: min, max: max))
    }
}

// MARK: - Quick Create Field

/// An inline text field for rapidly creating new items without opening a sheet.
struct QuickCreateField: View {
    let placeholder: String
    let action: (String) -> Void
    @State private var text = ""
    @FocusState private var isFocused: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus.circle.fill")
                .foregroundStyle(.accent)
                .font(.title3)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit {
                    let trimmed = text.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    action(trimmed)
                    text = ""
                }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            colorScheme == .dark
                ? QuillTheme.parchmentDark
                : QuillTheme.parchment
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
        )
    }
}

// MARK: - Dashboard Clock Mini

/// A compact clock display for the dashboard.
struct DashboardClockCard: View {
    @Bindable var clock: Clock

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            ClockFace(fills: clock.segmentFills, total: clock.totalSegments, size: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(clock.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(clock.filledCount)/\(clock.totalSegments)")
                    if clock.successCount > 0 && clock.failureCount > 0 {
                        Text("(\(clock.successCount)✓ \(clock.failureCount)✗)")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    clock.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(clock.filledCount <= 0)

                Button {
                    clock.advanceFailure()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(clock.isComplete ? Color.red.opacity(0.4) : Color.red)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(clock.isComplete)

                Button {
                    clock.advanceSuccess()
                } label: {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(clock.isComplete ? Color.accentColor.opacity(0.4) : Color.accentColor)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                .buttonStyle(.plain)
                .disabled(clock.isComplete)
            }
        }
        .padding(12)
        .background(
            colorScheme == .dark
                ? QuillTheme.parchmentDark
                : QuillTheme.parchment
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(QuillTheme.warmBorder, lineWidth: 0.5)
        )
        .quillCardShadow()
        .opacity(clock.isComplete ? 0.6 : 1.0)
    }
}

// MARK: - Empty State

struct QuillEmptyState: View {
    let icon: String
    let title: String
    let message: String
    var buttonTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(.tertiary)

            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
                .lineSpacing(2)

            if let buttonTitle, let action {
                Button(action: action) {
                    Text(buttonTitle)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
