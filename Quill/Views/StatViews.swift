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

/// One player's value for one stat. Type over it, or step it with a tap.
struct StatField: View {
    let stat: Stat
    let player: Player

    @Environment(\.modelContext) private var modelContext
    @State private var draft = ""
    /// The text when typing began, so leaving the box untouched changes nothing.
    @State private var original = ""
    @State private var selection: TextSelection?
    @FocusState private var isTyping: Bool
    #if os(iOS)
    @ScaledMetric private var height: CGFloat = 52
    #else
    @ScaledMetric private var height: CGFloat = 44
    #endif

    var body: some View {
        let entry = player.entry(for: stat)
        HStack(spacing: 0) {
            if let entry, entry.hasSteps {
                StepButton(title: "Lower \(label)", systemImage: "minus", isEnabled: entry.moved(by: -1) != nil) { step(by: -1) }
            }
            VStack(spacing: 0) {
                Text(stat.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
                TextField(label, text: $draft, selection: $selection, prompt: Text("–"))
                    .labelsHidden()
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
            if let entry, entry.hasSteps {
                StepButton(title: "Raise \(label)", systemImage: "plus", isEnabled: entry.moved(by: 1) != nil) { step(by: 1) }
            }
        }
        .padding(4)
        .frame(height: height)
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(isTyping ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator)) }
        .onChange(of: entry?.text ?? "", initial: true) { _, text in
            if !isTyping { show(text) }
        }
        .onChange(of: isTyping) { _, isTyping in
            if isTyping { selection = TextSelection(range: draft.startIndex..<draft.endIndex) } else { saveDraft() }
        }
        .onDisappear(perform: saveDraft)
    }

    private var label: String { "\(stat.name) for \(player.name)" }

    private func step(by change: Int) {
        saveDraft()
        if let moved = player.entry(for: stat)?.moved(by: change) { save(moved) }
    }

    private func saveDraft() {
        // The player or the stat may have been deleted while this was open.
        guard draft != original, player.modelContext != nil, stat.modelContext != nil else { return }
        save(StatEntry.typed(draft, over: player.entry(for: stat)))
    }

    private func save(_ entry: StatEntry?) {
        if entry != player.entry(for: stat) {
            modelContext.performUndoable("Change \(stat.name)") { player.setEntry(entry, for: stat) }
        }
        show(entry?.text ?? "")
    }

    private func show(_ text: String) {
        // A selection made in longer text would point past the end.
        selection = nil
        draft = text
        original = text
    }
}

// MARK: - Choosing what to track

/// The stats a GM tracks. None is a fine answer.
struct StatsSection: View {
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext
    @State private var name = ""
    @FocusState private var isNaming: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let stats = campaign.orderedStats
        Section {
            ForEach(stats) { stat in
                StatRow(stat: stat, campaign: campaign, isFirst: stat.id == stats.first?.id, isLast: stat.id == stats.last?.id)
            }
            HStack {
                TextField("New stat", text: $name, prompt: Text(stats.isEmpty ? "New stat, such as HP" : "New stat"))
                    .labelsHidden()
                    .focused($isNaming)
                    .onSubmit(add)
                Button("Add Stat", action: add)
                    .buttonStyle(.borderless)
                    .disabled(trimmed.isEmpty)
            }
        } header: {
            Text("Stats you track")
        } footer: {
            Text(stats.isEmpty
                 ? "Add whatever you want to keep an eye on for each player. If they keep their own sheets, leave this empty."
                 : "Only you can see a stat until you show it to players. Each player then sees their own.")
        }
    }

    /// Keeps the box ready for the next one.
    private func add() {
        guard !trimmed.isEmpty else { return }
        modelContext.performUndoable("Add Stat") { _ = campaign.addStat(named: trimmed) }
        name = ""
        isNaming = true
    }
}

private struct StatRow: View {
    @Bindable var stat: Stat
    let campaign: Campaign
    let isFirst: Bool
    let isLast: Bool

    @Environment(\.modelContext) private var modelContext
    @State private var isConfirming = false

    var body: some View {
        HStack(spacing: 12) {
            TextField("Name", text: $stat.name).labelsHidden()
            ShownToPlayersToggle(isShown: $stat.isShared)
            Menu("More for \(stat.name)", systemImage: "ellipsis.circle") {
                Button("Move Up", systemImage: "arrow.up") { move(by: -1) }.disabled(isFirst)
                Button("Move Down", systemImage: "arrow.down") { move(by: 1) }.disabled(isLast)
                Button("Delete Stat…", systemImage: "trash", role: .destructive) { isConfirming = true }
            }
            .rowMenu()
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .alert("Delete “\(stat.name)”?", isPresented: $isConfirming) {
            Button("Delete Stat", role: .destructive) {
                modelContext.performUndoable("Delete Stat") { modelContext.delete(stat) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every player's value for it goes too.")
        }
    }

    private func move(by step: Int) {
        modelContext.performUndoable("Move Stat") { campaign.moveStat(stat, by: step) }
    }
}
