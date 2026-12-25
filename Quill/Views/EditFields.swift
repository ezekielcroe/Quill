import SwiftData
import SwiftUI

/// A field that holds what is typed until the GM leaves it, then saves it as
/// one undo step. Players never read half a word, and an unfinished name
/// never shows up in a list. Text that only the GM sees can be stored as it is
/// typed instead, and is still one step.
struct HeldField<Field: View>: View {
    /// What is stored now.
    let text: String
    /// "Rename Thread", for the Undo menu.
    let action: String
    /// Off, typing is stored as it happens.
    var isHeld = true
    /// Offers to finish without leaving the field, below it.
    var offersUpdate = false
    /// Tidies what was typed. Nil brings back the old text.
    var tidy: (String) -> String? = { $0 }
    let save: (String) -> Void
    @ViewBuilder let field: (Binding<String>) -> Field

    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var draft: String?
    /// What text that isn't held was before the typing began.
    @State private var original: String?
    @FocusState private var isTyping: Bool

    var body: some View {
        field(Binding(get: { draft ?? text }, set: type))
            .focused($isTyping)
            .onSubmit(finish)
            .onChange(of: isTyping) { if !isTyping { finish() } }
            .onChange(of: scenePhase) { if scenePhase != .active { finish() } }
            .onDisappear(perform: finish)
        if offersUpdate, let draft, draft != text {
            HStack {
                Text("Players still see the old text").foregroundStyle(.secondary)
                Spacer()
                Button("Update Players", action: finish).buttonStyle(.borderless).rowTapTarget()
            }
            .font(.subheadline)
        }
    }

    private func type(_ new: String) {
        if isHeld {
            draft = new
        } else {
            draft = nil
            original = original ?? text
            modelContext.performWithoutUndo { save(new) }
        }
    }

    private func finish() {
        let typed = draft ?? text
        if let original, original != typed {
            // Back to the start first, so that the undo step covers it all.
            modelContext.performWithoutUndo { save(original) }
            modelContext.performUndoable(action) { save(typed) }
        } else if original == nil, let draft, let tidied = tidy(draft), tidied != text {
            modelContext.performUndoable(action) { save(tidied) }
        }
        draft = nil
        original = nil
    }
}

/// A name that can be changed in place. Clearing it brings the old one back,
/// because a thing without a name can't be found or tapped.
struct NameField: View {
    var label = "Name"
    let name: String
    /// What it names, for the Undo menu.
    let kind: String
    let rename: (String) -> Void

    var body: some View {
        HeldField(text: name, action: "Rename \(kind)", tidy: { Self.tidy($0) }, save: rename) {
            TextField(label, text: $0, prompt: Text(name))
        }
    }

    static func tidy(_ typed: String) -> String? { typed.trimmed.isEmpty ? nil : typed.trimmed }
}

/// A number that is stored when the GM leaves the field. The digits on the way
/// to it are numbers too, and none of them should move a date.
struct NumberField<Style: ParseableFormatStyle>: View where Style.FormatInput: Comparable, Style.FormatOutput == String {
    let label: String
    let number: Style.FormatInput
    let format: Style
    let limits: ClosedRange<Style.FormatInput>
    let width: CGFloat
    /// For the Undo menu.
    let action: String
    let save: (Style.FormatInput) -> Void

    var body: some View {
        HeldField(text: format.format(number), action: action, tidy: { format.tidy($0, within: limits) }) { tidied in
            if let new = try? format.parseStrategy.parse(tidied) { save(new) }
        } field: {
            TextField(label, text: $0).numberEntry(width: width)
        }
    }
}

extension ParseableFormatStyle where FormatInput: Comparable, FormatOutput == String {
    /// A typed number the way this style writes it, or nil if it isn't one.
    func tidy(_ typed: String, within limits: ClosedRange<FormatInput>) -> String? {
        (try? parseStrategy.parse(typed.trimmed)).map { format(min(max($0, limits.lowerBound), limits.upperBound)) }
    }
}

struct YearField: View {
    let label: String
    let year: Int
    let action: String
    let save: (Int) -> Void

    static let format = IntegerFormatStyle<Int>.number.grouping(.never)

    var body: some View {
        NumberField(label: label, number: year, format: Self.format, limits: CalendarMath.yearLimits, width: 64, action: action, save: save)
    }
}

extension View {
    /// The width is for text at its usual size, and grows with larger text.
    func numberEntry(width: CGFloat) -> some View { modifier(NumberEntry(width: width)) }

    /// Makes a text editor as tall as its text, within limits, so that the
    /// GM sees all of what they are about to share.
    func growsWithText(from minHeight: CGFloat, to maxHeight: CGFloat = 400) -> some View {
        modifier(GrowsWithText(minHeight: minHeight, maxHeight: maxHeight))
    }

    /// Keeps a text field's label beside it. On its own, iOS shows the label
    /// only while the field is empty.
    func fieldLabel(_ label: String) -> some View {
        LabeledContent(label) { labelsHidden().multilineTextAlignment(.trailing) }
    }
}

private struct NumberEntry: ViewModifier {
    let width: CGFloat
    @ScaledMetric private var textScale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.trailing)
            .frame(width: width * textScale)
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            #endif
    }
}

private struct GrowsWithText: ViewModifier {
    let minHeight: CGFloat
    let maxHeight: CGFloat

    /// 1 at the usual text size, and more when text is larger.
    @ScaledMetric private var scale = 1.0

    func body(content: Content) -> some View {
        content
            .font(.body)
            .frame(minHeight: minHeight * scale, maxHeight: maxHeight * scale)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension NameField {
    init<Item: PersistentModel>(_ label: String = "Name", for item: Item, _ keyPath: ReferenceWritableKeyPath<Item, String>, kind: String) {
        self.init(label: label, name: item[keyPath: keyPath], kind: kind) { item.set(keyPath, to: $0) }
    }
}

extension PersistentModel {
    /// Changes some text, unless this was deleted while its field was open.
    func set(_ keyPath: ReferenceWritableKeyPath<Self, String>, to text: String) {
        guard modelContext != nil, self[keyPath: keyPath] != text else { return }
        self[keyPath: keyPath] = text
        (self as? any Shareable)?.touch()
    }
}
