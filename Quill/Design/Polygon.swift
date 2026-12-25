import SwiftUI

/// A regular polygon with a corner at the top, like the die on the app's icon.
nonisolated struct Polygon: InsettableShape {
    let sides: Int
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addLines((0..<sides).map { Self.corner($0, of: sides, in: rect.insetBy(dx: inset, dy: inset)) })
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> Polygon { Polygon(sides: sides, inset: inset + amount) }

    /// Clockwise from the top.
    static func corner(_ index: Int, of sides: Int, in rect: CGRect) -> CGPoint {
        let angle = 2 * Double.pi * Double(index) / Double(sides) - .pi / 2
        let radius = min(rect.width, rect.height) / 2
        return CGPoint(x: rect.midX + radius * cos(angle), y: rect.midY + radius * sin(angle))
    }
}

/// The outline of a die, seen from the side that shows its number.
nonisolated struct DieShape: InsettableShape {
    let die: Die
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        return Path { path in
            path.addLines(Self.corners(of: die).map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) })
            path.closeSubpath()
        }
    }

    func inset(by amount: CGFloat) -> DieShape { DieShape(die: die, inset: inset + amount) }

    /// In a square one unit wide.
    private static func corners(of die: Die) -> [CGPoint] {
        let points: [(CGFloat, CGFloat)] = switch die {
        case .d4: [(0.5, 0.02), (1, 0.92), (0, 0.92)]
        case .d6: [(0.08, 0.08), (0.92, 0.08), (0.92, 0.92), (0.08, 0.92)]
        case .d8: [(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)]
        case .d10: [(0.5, 0), (1, 0.4), (1, 0.6), (0.5, 1), (0, 0.6), (0, 0.4)]
        case .d12: [(0.5, 0), (1, 0.38), (0.81, 0.98), (0.19, 0.98), (0, 0.38)]
        }
        return points.map { CGPoint(x: $0.0, y: $0.1) }
    }
}

extension StrokeStyle {
    /// A line that turns corners softly, for outlines of dice.
    static func rounded(_ width: CGFloat, dash: [CGFloat] = []) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineJoin: .round, dash: dash)
    }
}
