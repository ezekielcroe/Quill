import SwiftData
import SwiftUI

/// A track with the controls to move it, wherever it is listed.
struct TrackRow: View {
    let track: Track
    let campaign: Campaign
    var showsThread = false
    var strand: Strand?

    var body: some View {
        let tint = track.tint(in: campaign)
        VStack(alignment: .leading, spacing: 8) {
            // The buttons bring their own room.
            HStack(spacing: 0) {
                TrackDial(track: track, tint: tint).padding(.trailing, 12)
                if track.shape == .number {
                    // Two buttons and a meter need a line of their own in a
                    // narrow column.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 0) {
                            link
                            meter(tint).frame(width: 128).padding(.horizontal, 12)
                            share
                            TrackSteps(track: track)
                        }
                        VStack(spacing: 0) {
                            HStack(spacing: 0) { link; share }
                            HStack(spacing: 12) { meter(tint); TrackSteps(track: track) }
                        }
                    }
                } else {
                    link
                    share
                    TrackSteps(track: track)
                }
            }
            .background(alignment: .leading) { strand }
            if track.shape == .dice { DicePool(track: track, tint: tint) }
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .recordMenu(for: track)
    }

    private var link: some View {
        RowLink(to: .track(track.id)) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.name).font(.story(.body))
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

    private var share: some View {
        ShareMenu(item: track, campaign: campaign, namesAudience: false)
    }

    /// An empty stretch where there is no maximum, so the buttons stay put.
    private func meter(_ tint: Color) -> some View {
        Meter(amount: track.amount, limit: track.limit ?? 0, tint: tint).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The line that a thread's dials hang on, above and below one of them.
struct Strand: View {
    let color: Color
    /// Whether there is another dial further down.
    let continues: Bool
    /// The gap to the row above, which the line crosses.
    static let reach: CGFloat = 8

    var body: some View {
        VStack(spacing: TrackDial.size) {
            Rectangle().padding(.top, -Self.reach)
            Rectangle().opacity(continues ? 1 : 0)
        }
        .foregroundStyle(color.opacity(0.4))
        .frame(width: 2)
        .padding(.leading, TrackDial.size / 2 - 1)
        .accessibilityHidden(true)
    }
}

/// A finished dial can't be pressed, but it stays as bright as the others.
private struct DialButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// How far along a track is. A tap on a die with facets fills the next one.
struct TrackDial: View {
    static let size: CGFloat = 52

    let track: Track
    let tint: Color

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        switch track.shape {
        case .segments:
            Button { modelContext.move(track, by: 1) } label: {
                FacetGauge(filled: track.amount, total: track.limit ?? 1, tint: tint, size: Self.size)
                    .overlay {
                        Image(systemName: track.isComplete ? "checkmark" : "plus")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(tint)
                            .frame(width: 22, height: 22)
                            .background(.panel, in: .circle)
                            // The dial keeps its size, so its sign does too.
                            .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    }
                    .contentShape(.circle)
            }
            .buttonStyle(DialButtonStyle())
            .buttonRepeatBehavior(.enabled)
            .disabled(track.isComplete)
            .sensoryFeedback(.impact(weight: .light), trigger: track.amount)
            .accessibilityLabel("Move \(track.name) forward")
            .accessibilityValue(track.summary)
        case .number:
            Text("\(track.amount)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
                .padding(8)
                .frame(width: Self.size, height: Self.size)
                .background { Polygon(sides: 6).inset(by: 1).stroke(tint, style: .rounded(2)) }
                .accessibilityHidden(true)
        case .dice:
            Image(systemName: "dice")
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: Self.size, height: Self.size)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Moving

extension ModelContext {
    func move(_ track: Track, by change: Int) {
        // Otherwise there would be an undo step that does nothing.
        guard track.canMove(by: change) else { return }
        performUndoable("Move Track") { _ = track.move(by: change) }
    }
}

/// Moves a track, as long as it can go that way.
struct TrackStepButton: View {
    let track: Track
    /// 1 for forward and -1 for back.
    let change: Int

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        StepButton(title: "Move \(track.name) \(change > 0 ? "forward" : "back")", systemImage: change > 0 ? "plus" : "minus",
                   isEnabled: track.canMove(by: change)) {
            modelContext.move(track, by: change)
        }
    }
}

/// The buttons beside a track. Segments go forward from their dial, so they
/// only need the way back.
private struct TrackSteps: View {
    let track: Track

    var body: some View {
        if track.shape != .dice {
            HStack(spacing: 0) {
                TrackStepButton(track: track, change: -1)
                if track.shape == .number { TrackStepButton(track: track, change: 1) }
            }
        }
    }
}

// MARK: - Dice

/// A pool of dice in their own shapes. Tapping one steps it up or down, or
/// takes it out.
struct DicePool: View {
    let track: Track
    let tint: Color
    var size: CGFloat = 48

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        let dice = track.dice
        Wrap {
            // Dice of one size are alike, so their place is the only identity.
            ForEach(Array(dice.enumerated()), id: \.offset) { index, die in
                Menu {
                    if let larger = die.larger { Button("Step Up to \(larger.name)") { replace(index, with: larger) } }
                    if let smaller = die.smaller { Button("Step Down to \(smaller.name)") { replace(index, with: smaller) } }
                    Button("Remove \(die.name)", role: .destructive) { replace(index, with: nil) }
                } label: {
                    DieFace(die: die, tint: tint).frame(width: size, height: size)
                }
                .accessibilityLabel(die.name)
            }
            Menu {
                ForEach(Die.allCases) { die in
                    Button(die.name) { change(to: dice + [die]) }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint)
                    .frame(width: size, height: size)
                    .background { Polygon(sides: 6).inset(by: 1).stroke(tint.opacity(0.6), style: .rounded(1.5, dash: [4, 4])) }
                    .contentShape(.rect)
            }
            .accessibilityLabel("Add Die")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
    }

    private func replace(_ index: Int, with die: Die?) {
        var changed = track.dice
        changed.remove(at: index)
        change(to: changed + [die].compactMap { $0 })
    }

    private func change(to dice: [Die]) {
        modelContext.performUndoable("Change Dice") { _ = track.setDice(dice) }
    }
}

private struct DieFace: View {
    let die: Die
    let tint: Color

    var body: some View {
        Text("\(die.rawValue)")
            .font(.headline)
            .monospacedDigit()
            .foregroundStyle(tint)
            // The middle of a triangle is below the middle of its box.
            .padding(.top, die == .d4 ? 12 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { DieShape(die: die).inset(by: 2).fill(tint.opacity(0.14)) }
            .overlay { DieShape(die: die).inset(by: 2).stroke(tint, style: .rounded(1.5)) }
            .contentShape(.rect)
    }
}
