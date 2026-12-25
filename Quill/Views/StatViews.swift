import SwiftData
import SwiftUI

// MARK: - On the Table screen

/// A player's stats at a glance. Whatever has a maximum goes up and down in
/// play, so it gets a meter and buttons. The rest are read far more often than
/// they change, and open when tapped.
struct StatSummary: View {
    let player: Player
    let stats: [Stat]

    var body: some View {
        let resources = stats.filter(isResource)
        let traits = stats.filter { !isResource($0) }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(resources) { ResourceRow(stat: $0, player: player) }
            if !traits.isEmpty {
                CardColumns(narrowest: 84, spacing: 8) {
                    ForEach(traits) { TraitButton(stat: $0, player: player) }
                }
            }
        }
    }

    private func isResource(_ stat: Stat) -> Bool {
        let line = player.line(for: stat)
        return line.isTracked && line.maximum != nil
    }
}

private struct ResourceRow: View {
    let stat: Stat
    let player: Player

    @ScaledMetric private var valueWidth: CGFloat = 56

    var body: some View {
        let line = player.line(for: stat)
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(stat.name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).accessibilityHidden(true)
                if case .number(let amount) = line.entry, let limit = line.maximum {
                    Meter(amount: amount, limit: limit, tint: .accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StatValueField(stat: stat, player: player, isInTable: false)
                .frame(width: valueWidth + 2 * StepButton.width)
                .frame(minHeight: 44)
        }
    }
}

/// A stat without a maximum. A tap opens it to change.
private struct TraitButton: View {
    let stat: Stat
    let player: Player

    @State private var isChanging = false

    var body: some View {
        let value = player.line(for: stat).text
        Button { isChanging = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(stat.name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(value.isEmpty ? "–" : value).font(.title3.weight(.medium)).monospacedDigit().lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(stat.name) for \(player.name)")
        .accessibilityValue(value.isEmpty ? "Not set" : value)
        .popover(isPresented: $isChanging) {
            VStack(spacing: 8) {
                Text("\(player.name)'s \(stat.name)").font(.headline)
                StatValueField(stat: stat, player: player, isInTable: true).frame(width: 200, height: 52)
            }
            .padding(16)
            .presentationCompactAdaptation(.popover)
        }
    }
}

// MARK: - Values

/// One player's value for one stat. Type over it, or step it with a tap.
struct StatValueField: View {
    let stat: Stat
    let player: Player
    /// A table has the maximum in a cell of its own.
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
