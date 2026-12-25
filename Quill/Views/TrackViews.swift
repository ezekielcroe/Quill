import SwiftData
import SwiftUI

// MARK: - Row

/// A track with the controls to move it, wherever it is listed.
struct TrackRow: View {
    let track: Track
    let campaign: Campaign
    var showsThread = false

    @Environment(Router.self) private var router

    var body: some View {
        TrackLine(track: track) {
            Button {
                router.open(.track(track.id))
            } label: {
                HStack(spacing: 12) {
                    TrackGauge(track: track)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.name)
                        HStack(spacing: 8) {
                            Text(track.isComplete ? "Complete" : track.summary).monospacedDigit()
                            if showsThread, let thread = track.thread { Text(thread.name) }
                        }
                        .lineLimit(1)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                }
            }
            .buttonStyle(.row)
            ShareMenu(item: track, campaign: campaign)
        }
        .recordMenu(for: track)
    }
}

/// A track with its controls: beside it, or below for dice, which need room.
private struct TrackLine<Content: View>: View {
    let track: Track
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                content
                if track.shape != .dice { TrackControls(track: track) }
            }
            if track.shape == .dice { TrackControls(track: track) }
        }
    }
}

/// How far along a track is. Numbers and dice say so themselves.
struct TrackGauge: View {
    let track: Track
    var size: CGFloat = 32

    var body: some View {
        ZStack {
            if track.shape == .dice {
                Image(systemName: "dice").font(.title2)
            } else if let limit = track.limit {
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 5)
                    Circle()
                        .trim(from: 0, to: Double(track.amount) / Double(max(limit, 1)))
                        .stroke(.tint, style: StrokeStyle(lineWidth: 5, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                .padding(2.5)
            } else {
                Image(systemName: "number").font(.title2)
            }
        }
        .foregroundStyle(.secondary)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Moving

struct TrackControls: View {
    let track: Track

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Group {
            if track.shape == .dice {
                DicePool(dice: track.dice) { dice in
                    modelContext.performUndoable("Change Dice") { _ = track.setDice(dice) }
                }
            } else {
                HStack(spacing: 8) {
                    Button("Move \(track.name) back", systemImage: "minus") { move(by: -1) }
                        .disabled(track.amount == 0)
                    Button("Move \(track.name) forward", systemImage: "plus") { move(by: 1) }
                        .disabled(track.isComplete)
                }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(TrackButtonStyle())
    }

    private func move(by change: Int) {
        modelContext.performUndoable("Move Track") { _ = track.move(by: change) }
    }
}

private struct TrackButtonStyle: ButtonStyle {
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

/// A pool of dice. Tapping one steps it up or down, or takes it out.
private struct DicePool: View {
    let dice: [Die]
    let onChange: ([Die]) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48, maximum: 56), spacing: 8)], alignment: .leading, spacing: 8) {
            // Dice of one size are alike, so their place is the only identity.
            ForEach(Array(dice.enumerated()), id: \.offset) { index, die in
                Menu {
                    if let larger = die.larger { Button("Step Up to \(larger.name)") { replace(index, with: larger) } }
                    if let smaller = die.smaller { Button("Step Down to \(smaller.name)") { replace(index, with: smaller) } }
                    Button("Remove \(die.name)", role: .destructive) { replace(index, with: nil) }
                } label: {
                    Text(die.name).monospacedDigit().frame(maxWidth: .infinity)
                }
            }
            Menu {
                ForEach(Die.allCases) { die in
                    Button(die.name) { onChange(dice + [die]) }
                }
            } label: {
                Label("Add Die", systemImage: "plus").frame(maxWidth: .infinity)
            }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
    }

    private func replace(_ index: Int, with die: Die?) {
        var changed = dice
        changed.remove(at: index)
        onChange(changed + [die].compactMap { $0 })
    }
}

// MARK: - New

struct NewTrackButton: View {
    let campaign: Campaign
    var thread: StoryThread?

    @State private var isAdding = false

    var body: some View {
        Button("New Track", systemImage: "plus") { isAdding = true }
            .sheet(isPresented: $isAdding) { NewTrackSheet(campaign: campaign, thread: thread) }
    }
}

struct NewTrackSheet: View {
    let campaign: Campaign
    let thread: StoryThread?
    /// The note it is being made from, if any.
    let excerpt: Excerpt?
    let onCreate: (Track) -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @FocusState private var isNaming: Bool
    @State private var shape = Track.Shape.segments
    @State private var segments = 6
    @State private var maximum = 12
    @State private var hasMaximum = false

    init(campaign: Campaign, thread: StoryThread? = nil, excerpt: Excerpt? = nil,
         onCreate: @escaping (Track) -> Void = { _ in }) {
        self.campaign = campaign
        self.thread = thread
        self.excerpt = excerpt
        self.onCreate = onCreate
        _name = State(initialValue: excerpt?.name ?? "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                    .focused($isNaming)
                    .onAppear { isNaming = true }
                Section {
                    Picker("Shape", selection: $shape) {
                        ForEach(Track.Shape.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch shape {
                    case .segments:
                        Stepper("\(segments) segments", value: $segments, in: 2...24)
                    case .number:
                        Toggle("Has a maximum", isOn: $hasMaximum)
                        if hasMaximum { Stepper("Up to \(maximum)", value: $maximum, in: 1...999) }
                    case .dice:
                        EmptyView()
                    }
                } footer: {
                    Text(shape.explanation)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("New Track")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: create).disabled(trimmed.isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 300)
        #endif
    }

    private func create() {
        let limit: Int? = switch shape {
        case .segments: segments
        case .number: hasMaximum ? maximum : nil
        case .dice: nil
        }
        let track = Track(name: trimmed, shape: shape, limit: limit)
        modelContext.performUndoable("Add Track") {
            modelContext.insert(track)
            track.campaign = campaign
            track.thread = thread
            if let excerpt { Bank.fill(track, from: excerpt) }
        }
        dismiss()
        onCreate(track)
    }
}

extension Track.Shape {
    var name: String { rawValue.capitalized }

    var explanation: String {
        switch self {
        case .segments: "A set number of steps to fill, such as a clock or a countdown."
        case .number: "Goes up and down one at a time, such as Fear."
        case .dice: "A pool of dice that grows and shrinks, such as Doom."
        }
    }
}

// MARK: - Detail

struct TrackDetailView: View {
    @Bindable var track: Track
    let campaign: Campaign

    var body: some View {
        Form {
            Section { RecordHeader(record: track, campaign: campaign) }
            TrackProgressSection(track: track, campaign: campaign)
            RecordTextSection(record: track)
            TrackHistorySection(track: track)
            NotesSection(item: track, campaign: campaign)
        }
        .formStyle(.grouped)
        .navigationTitle(track.name)
    }
}

private struct TrackProgressSection: View {
    @Bindable var track: Track
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section("Progress") {
            TrackLine(track: track) {
                TrackGauge(track: track, size: 44)
                Text(track.summary).font(.title3.weight(.semibold)).monospacedDigit()
                Spacer()
            }
            if track.shape != .dice, let limit = track.limit {
                Stepper(track.shape == .segments ? "\(limit) segments" : "Up to \(limit)",
                        value: Binding(get: { limit }, set: setLimit), in: 1...999)
            }
            Picker("Thread", selection: threadID) {
                Text("None").tag(UUID?.none)
                ForEach(campaign.allThreads.filter { !$0.isArchived || $0.id == track.thread?.id }.inOrder) {
                    Text($0.name).tag(Optional($0.id))
                }
            }
        }
    }

    private func setLimit(_ limit: Int) {
        modelContext.performUndoable("Change Track") {
            track.limit = limit
            track.touch()
        }
    }

    private var threadID: Binding<UUID?> {
        Binding(get: { track.thread?.id }, set: { id in
            modelContext.performUndoable("Change Thread") {
                track.thread = campaign.allThreads.first { $0.id == id }
                track.touch()
            }
        })
    }
}

/// Every move, newest first, with room to say what caused it.
private struct TrackHistorySection: View {
    let track: Track

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let steps = track.orderedSteps
        if !steps.isEmpty {
            Section {
                ForEach(steps.reversed()) { TrackStepRow(step: $0, track: track) }
                Button("Undo Last Move", systemImage: "arrow.uturn.backward") {
                    modelContext.performUndoable("Undo Last Move") { track.undoLastStep() }
                }
            } header: {
                Text("What moved it")
            } footer: {
                Text("Players who can see this track read a reason only if you show it to them.")
            }
        }
    }
}

private struct TrackStepRow: View {
    @Bindable var step: TrackStep
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            Text(track.shape == .dice ? step.diceSummary : "\(step.amount)")
                .monospacedDigit()
                .frame(minWidth: 32, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                TextField("What moved it", text: $step.reason, prompt: Text("Add a reason"), axis: .vertical)
                    .labelsHidden()
                Text(step.createdAt, format: .dateTime.day().month().hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !step.reason.isEmpty {
                Toggle(isOn: $step.isReasonShared) {
                    // A Label would take the form's own layout for icons.
                    HStack(spacing: 6) {
                        Image(systemName: step.isReasonShared ? "eye" : "eye.slash").accessibilityHidden(true)
                        Text(step.isReasonShared ? "Shown to players" : "Show to players")
                    }
                }
                .toggleStyle(.button)
                .fixedSize()
            }
        }
    }
}

private extension TrackStep {
    var diceSummary: String { dice.isEmpty ? "No dice" : dice.map(\.name).joined(separator: " ") }
}
