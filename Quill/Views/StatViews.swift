import SwiftData
import SwiftUI

// MARK: - Values

/// A player's stats, in columns that line up from one player to the next.
struct StatGrid: View {
    let player: Player
    let stats: [Stat]

    #if os(iOS)
    private static let narrowest: CGFloat = 156
    #else
    private static let narrowest: CGFloat = 136
    #endif

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.narrowest, maximum: 240), spacing: 8)],
                  alignment: .leading, spacing: 8) {
            ForEach(stats) { StatField(stat: $0, player: player) }
        }
    }
}

/// One stat in a box of its own, for a screen where room is short.
private struct StatField: View {
    let stat: Stat
    let player: Player

    #if os(iOS)
    @ScaledMetric private var height: CGFloat = 52
    #else
    @ScaledMetric private var height: CGFloat = 44
    #endif

    var body: some View {
        StatValueField(stat: stat, player: player, isInTable: false)
            .padding(4)
            .frame(height: height)
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(.separator) }
    }
}

/// One player's value for one stat. Type over it, or step it with a tap.
struct StatValueField: View {
    let stat: Stat
    let player: Player
    /// A table names the stat and its maximum in other cells.
    let isInTable: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var draft = ""
    /// The text when typing began, so leaving the box untouched changes nothing.
    @State private var original = ""
    @State private var selection: TextSelection?
    @FocusState private var isTyping: Bool

    var body: some View {
        let line = player.line(for: stat)
        let hasSteps = line.entry?.hasSteps == true
        HStack(spacing: 0) {
            if hasSteps {
                StepButton(title: "Lower \(label)", systemImage: "minus", isEnabled: line.moved(by: -1) != nil) { step(by: -1) }
            }
            VStack(spacing: 0) {
                if !isInTable {
                    Text(stat.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                TextField(label, text: $draft, selection: $selection, prompt: Text("–"))
                    .labelsHidden()
                    .accessibilityLabel(label)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.8)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.sentences)
                    #endif
                    .focused($isTyping)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
            .onTapGesture { isTyping = true }
            if hasSteps {
                StepButton(title: "Raise \(label)", systemImage: "plus", isEnabled: line.moved(by: 1) != nil) { step(by: 1) }
            }
        }
        .onChange(of: text(of: line), initial: true) { _, text in
            if !isTyping { show(text) }
        }
        .onChange(of: isTyping) { _, isTyping in
            if isTyping { selection = TextSelection(range: draft.startIndex..<draft.endIndex) } else { saveDraft() }
        }
        .onDisappear(perform: saveDraft)
    }

    private var label: String { "\(stat.name) for \(player.name)" }

    private func text(of line: StatLine) -> String { isInTable ? line.entry?.text ?? "" : line.text }

    private func step(by change: Int) {
        saveDraft()
        if let moved = player.line(for: stat).moved(by: change) { save(moved) }
    }

    private func saveDraft() {
        // The player or the stat may have been deleted while this was open.
        guard draft != original, player.modelContext != nil, stat.modelContext != nil else { return }
        save(player.line(for: stat).typing(draft))
    }

    private func save(_ line: StatLine) {
        if line != player.line(for: stat) {
            modelContext.performUndoable("Change \(stat.name)") { player.setLine(line, for: stat) }
        }
        show(text(of: line))
    }

    private func show(_ text: String) {
        // A selection made in longer text would point past the end.
        selection = nil
        draft = text
        original = text
    }
}
