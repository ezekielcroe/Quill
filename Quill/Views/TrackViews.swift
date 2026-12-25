import SwiftData
import SwiftUI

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

    var body: some View {
        NavigationStack {
            PageForm {
                NewNameField(name: $name)
                Section {
                    Picker("Shape", selection: $shape) {
                        ForEach(Track.Shape.allCases) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch shape {
                    case .segments:
                        Stepper("\(segments) segments", value: $segments, in: shape.limits)
                    case .number:
                        Toggle("Has a maximum", isOn: $hasMaximum)
                        if hasMaximum { Stepper("Up to \(maximum)", value: $maximum, in: shape.limits) }
                    case .dice:
                        EmptyView()
                    }
                } footer: {
                    Text(shape.explanation)
                }
            }
            .navigationTitle("New Track")
            .sheetButtons("Add", isDisabled: name.trimmed.isEmpty, action: create)
        }
        .sheetSize(width: 400, height: 300)
    }

    private func create() {
        let limit: Int? = switch shape {
        case .segments: segments
        case .number: hasMaximum ? maximum : nil
        case .dice: nil
        }
        let track = Track(name: name.trimmed, shape: shape, limit: limit)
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
        RecordPage {
            Section { RecordHeader(record: track, campaign: campaign) }
            TrackProgressSection(track: track, campaign: campaign)
        } links: {
            RecordTextSection(record: track)
            TrackHistorySection(track: track)
            NotesSection(item: track, campaign: campaign)
        }
        .navigationTitle(track.name)
    }
}

private struct TrackProgressSection: View {
    @Bindable var track: Track
    let campaign: Campaign

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        Section("Progress") {
            TrackBoard(track: track, tint: track.tint(in: campaign))
            if track.shape != .dice, let limit = track.limit {
                Stepper(track.shape == .segments ? "\(limit) segments" : "Up to \(limit)",
                        value: Binding(get: { limit }, set: setLimit), in: track.shape.limits)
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

/// The track itself, large enough to tap the facet it should reach.
private struct TrackBoard: View {
    let track: Track
    let tint: Color

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        VStack(spacing: 12) {
            switch track.shape {
            case .segments:
                FacetGauge(filled: track.amount, total: track.limit ?? 1, tint: tint, size: 200) { index in
                    // The last one filled empties again.
                    let target = index + 1 == track.amount ? index : index + 1
                    modelContext.move(track, by: target - track.amount)
                }
                .sensoryFeedback(.impact(weight: .light), trigger: track.amount)
                .accessibilityElement()
                .accessibilityLabel(track.name)
                .accessibilityValue(track.summary)
                .accessibilityAdjustableAction { direction in
                    modelContext.move(track, by: direction == .increment ? 1 : -1)
                }
                Text(track.isComplete ? "Complete" : track.summary).font(.headline).monospacedDigit()
            case .number:
                HStack(spacing: 24) {
                    TrackStepButton(track: track, change: -1)
                    Text("\(track.amount)").font(.largeTitle.weight(.semibold)).monospacedDigit().frame(minWidth: 72)
                    TrackStepButton(track: track, change: 1)
                }
                if let limit = track.limit { Meter(amount: track.amount, limit: limit, tint: tint).frame(maxWidth: 240) }
            case .dice:
                DicePool(track: track, tint: tint, size: 64)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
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
                    modelContext.performForGood { track.undoLastStep() }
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
                .frame(minWidth: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HeldField(text: step.reason, action: "Change Reason", isHeld: step.isReasonShared) { step.set(\.reason, to: $0) } field: {
                    TextField("What moved it", text: $0, prompt: Text("Add a reason"), axis: .vertical).labelsHidden().font(.story(.body))
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        date
                        Spacer(minLength: 8)
                        sharing
                    }
                    .frame(minHeight: 32)
                    VStack(alignment: .leading, spacing: 8) {
                        date
                        sharing
                    }
                }
            }
        }
    }

    private var date: some View {
        Text(step.createdAt, format: .dateTime.day().month().hour().minute())
            .lineLimit(1)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder private var sharing: some View {
        if !step.reason.isEmpty { ShownToPlayersToggle(isShown: $step.isReasonShared) }
    }
}

private extension TrackStep {
    var diceSummary: String { dice.isEmpty ? "No dice" : dice.map(\.name).joined(separator: " ") }
}
