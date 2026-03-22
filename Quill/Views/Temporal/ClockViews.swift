import SwiftUI
import SwiftData

// MARK: - Clock List

struct ClockListView: View {
    @Bindable var campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var showingNewClock = false
    @State private var showCompleted = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                HintBanner.clocks
                    .padding(.horizontal, 16)
                if activeClocks.isEmpty && completedClocks.isEmpty {
                    QuillEmptyState(
                        icon: "clock.fill",
                        title: "No Clocks",
                        message: "Clocks track progress toward events, threats, or faction goals.",
                        buttonTitle: "New Clock",
                        action: { showingNewClock = true }
                    )
                    .padding(.top, 60)
                }

                ForEach(activeClocks) { clock in
                    ClockCard(clock: clock, campaign: campaign)
                }

                if !completedClocks.isEmpty {
                    DisclosureGroup(
                        "\(completedClocks.count) Completed",
                        isExpanded: $showCompleted
                    ) {
                        ForEach(completedClocks) { clock in
                            ClockCard(clock: clock, campaign: campaign)
                                .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
            .padding(16)
        }
        .navigationTitle("Clocks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingNewClock = true } label: {
                    Label("New Clock", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewClock) {
            NewClockView(campaign: campaign)
        }
    }

    private var activeClocks: [Clock] {
        campaign.allClocks.filter { !$0.isComplete }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var completedClocks: [Clock] {
        campaign.allClocks.filter { $0.isComplete }.sorted { $0.sortOrder < $1.sortOrder }
    }
}

// MARK: - Clock Card

struct ClockCard: View {
    @Bindable var clock: Clock
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @State private var showingEditor = false

    var body: some View {
        SectionCard {
            VStack(spacing: 12) {
                // Header: name + clock face
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(clock.name)
                            .font(.headline)
                        if !clock.clockDescription.isEmpty {
                            Text(clock.clockDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        // Progress summary with success/failure breakdown
                        HStack(spacing: 6) {
                            Text("\(clock.filledCount) / \(clock.totalSegments)")
                                .monospacedDigit()
                            if clock.filledCount > 0 {
                                HStack(spacing: 3) {
                                    if clock.successCount > 0 {
                                        HStack(spacing: 2) {
                                            Circle().fill(Color.accentColor).frame(width: 6, height: 6)
                                            Text("\(clock.successCount)")
                                        }
                                    }
                                    if clock.failureCount > 0 {
                                        HStack(spacing: 2) {
                                            Circle().fill(Color.red).frame(width: 6, height: 6)
                                            Text("\(clock.failureCount)")
                                        }
                                    }
                                }
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    Spacer()

                    ClockFace(fills: clock.segmentFills, total: clock.totalSegments, size: 64)
                }

                // Segment bar + controls
                HStack(spacing: 8) {
                    // Undo button
                    Button {
                        clock.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .frame(width: 32, height: 26)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(clock.filledCount <= 0)
                    .help("Undo last fill")

                    // Segment bar
                    HStack(spacing: 2) {
                        ForEach(0..<clock.totalSegments, id: \.self) { index in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(segmentBarColor(at: index))
                                .frame(height: 22)
                        }
                    }

                    // Failure button
                    Button {
                        clock.advanceFailure()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 26)
                            .background(clock.isComplete ? Color.red.opacity(0.4) : Color.red)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .disabled(clock.isComplete)
                    .help("Fill as failure")

                    // Success button
                    Button {
                        clock.advanceSuccess()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 32, height: 26)
                            .background(clock.isComplete ? Color.accentColor.opacity(0.4) : Color.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .disabled(clock.isComplete)
                    .help("Fill as success")

                    Spacer()

                    Menu {
                        Button("Edit") { showingEditor = true }
                        Button("Reset") { clock.reset() }
                        Divider()
                        Button("Delete", role: .destructive) {
                            modelContext.delete(clock)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                    }
                    .menuStyle(.borderlessButton)
                    .frame(width: 20)
                }
            }
        }
        .opacity(clock.isComplete ? 0.7 : 1.0)
        .sheet(isPresented: $showingEditor) {
            ClockEditorView(clock: clock)
        }
    }

    private func segmentBarColor(at index: Int) -> Color {
        guard let fill = clock.fillType(at: index) else {
            return Color.accentColor.opacity(0.12)
        }
        return fill == .success ? Color.accentColor : Color.red
    }
}

// MARK: - Clock Face (Segmented Circle)

struct ClockFace: View {
    let fills: [SegmentFill]
    let total: Int
    let size: CGFloat

    /// Legacy convenience initializer for views that don't have fills yet (e.g. NewClockView preview).
    init(filled: Int = 0, total: Int, size: CGFloat) {
        self.fills = Array(repeating: .success, count: filled)
        self.total = total
        self.size = size
    }

    init(fills: [SegmentFill], total: Int, size: CGFloat) {
        self.fills = fills
        self.total = total
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.accentColor.opacity(0.15), lineWidth: 2)

            ForEach(0..<total, id: \.self) { index in
                ClockSegment(
                    index: index,
                    total: total,
                    fill: index < fills.count ? fills[index] : nil
                )
            }

            ForEach(0..<total, id: \.self) { index in
                let angle = Angle.degrees(Double(index) / Double(total) * 360 - 90)
                let line = lineEnd(angle: angle, radius: size / 2)
                Path { path in
                    path.move(to: CGPoint(x: size / 2, y: size / 2))
                    path.addLine(to: line)
                }
                .stroke(Color(white: 0.2).opacity(0.5), lineWidth: 1)
            }
        }
        .frame(width: size, height: size)
    }

    private func lineEnd(angle: Angle, radius: CGFloat) -> CGPoint {
        CGPoint(
            x: radius + CGFloat(cos(angle.radians)) * radius,
            y: radius + CGFloat(sin(angle.radians)) * radius
        )
    }
}

struct ClockSegmentShape: Shape {
    let index: Int
    let total: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let startAngle = Angle.degrees(Double(index) / Double(total) * 360 - 90)
        let endAngle = Angle.degrees(Double(index + 1) / Double(total) * 360 - 90)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        path.closeSubpath()
        return path
    }
}

struct ClockSegment: View {
    let index: Int
    let total: Int
    let fill: SegmentFill?

    var body: some View {
        ClockSegmentShape(index: index, total: total)
            .fill(segmentColor)
    }

    private var segmentColor: Color {
        guard let fill else { return Color.clear }
        return fill == .success ? Color.accentColor : Color.red
    }
}

// MARK: - New Clock

struct NewClockView: View {
    let campaign: Campaign
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var segments = 4

    private let commonSegments = [4, 6, 8, 10, 12]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Clock Name", text: $name)
                    TextField("Description (optional)", text: $description, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Segments") {
                    HStack(spacing: 12) {
                        ForEach(commonSegments, id: \.self) { count in
                            Button {
                                segments = count
                            } label: {
                                Text("\(count)")
                                    .font(.headline)
                                    .frame(width: 44, height: 44)
                                    .background(segments == count ? Color.accentColor : Color.accentColor.opacity(0.1))
                                    .foregroundStyle(segments == count ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Stepper("Custom: \(segments) segments", value: $segments, in: 1...20)
                }

                Section("Preview") {
                    HStack {
                        Spacer()
                        ClockFace(filled: 0, total: segments, size: 100)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle("New Clock")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 350)
        #endif
    }

    private func create() {
        let clock = Clock(name: name.trimmingCharacters(in: .whitespaces), segments: segments, description: description)
        clock.sortOrder = campaign.allClocks.count
        clock.campaign = campaign
        modelContext.insert(clock)
        dismiss()
    }
}

// MARK: - Clock Editor

struct ClockEditorView: View {
    @Bindable var clock: Clock
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $clock.name)
                    TextField("Description", text: $clock.clockDescription, axis: .vertical)
                        .lineLimit(2...6)
                }

                Section("Segments") {
                    Stepper("Total: \(clock.totalSegments)", value: $clock.totalSegments, in: max(clock.filledCount, 1)...20)
                    LabeledContent("Filled", value: "\(clock.filledCount)")
                    if clock.filledCount > 0 {
                        LabeledContent("Successes", value: "\(clock.successCount)")
                        LabeledContent("Failures", value: "\(clock.failureCount)")
                    }
                }

                Section("Preview") {
                    HStack {
                        Spacer()
                        ClockFace(fills: clock.segmentFills, total: clock.totalSegments, size: 100)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }

                Section("Fill History") {
                    if clock.segmentFills.isEmpty {
                        Text("No segments filled yet")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(clock.segmentFills.enumerated()), id: \.offset) { index, fill in
                            HStack(spacing: 8) {
                                Text("\(index + 1).")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                    .frame(width: 24, alignment: .trailing)
                                Circle()
                                    .fill(fill == .success ? Color.accentColor : Color.red)
                                    .frame(width: 10, height: 10)
                                Text(fill.displayName)
                                    .font(.subheadline)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Edit Clock")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 350)
        #endif
    }
}
