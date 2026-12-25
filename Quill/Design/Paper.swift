import SwiftUI

/// A sheet of paper with one corner turned over. Handouts are drawn on it, so
/// that they look like something to pass across the table.
struct Paper: ViewModifier {
    /// The colour of the turned corner. Teal once players have the handout.
    let tint: Color
    /// How much of the edge is turned over.
    var turn: CGFloat = 22

    func body(content: Content) -> some View {
        content
            .clipShape(PaperShape(turn: turn))
            .background(.panel, in: PaperShape(turn: turn))
            .overlay { PaperShape(turn: turn).stroke(.primary.opacity(0.12)) }
            .overlay(alignment: .topTrailing) { TurnedCorner().fill(tint).frame(width: turn, height: turn) }
    }
}

private nonisolated struct PaperShape: Shape {
    let turn: CGFloat

    func path(in rect: CGRect) -> Path {
        let radius = min(turn / 4, 6)
        return Path { path in
            path.move(to: CGPoint(x: rect.maxX - turn, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + turn))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: radius)
            path.closeSubpath()
        }
    }
}

private nonisolated struct TurnedCorner: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: rect.width / 5)
            path.closeSubpath()
        }
    }
}

/// A handout at the size of an icon.
struct PaperIcon: View {
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach([14, 14, 9], id: \.self) { Capsule().frame(width: $0, height: 1.5) }
        }
        .foregroundStyle(.tertiary)
        .padding(.top, 8)
        .frame(width: 28, height: 36)
        .modifier(Paper(tint: tint, turn: 9))
        .accessibilityHidden(true)
    }
}
