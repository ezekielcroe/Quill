import SwiftUI

extension ShapeStyle where Self == LinearGradient {
    /// The sky on the app's icon. Only dates and campaign covers sit on it, and
    /// it looks the same in light and dark mode.
    static var night: LinearGradient {
        LinearGradient(colors: [Color.nightTop, Color.nightBase], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// A card whose top is the night sky, such as today's date or a campaign's
/// cover.
struct NightCard<Header: View, Content: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.night)
                .foregroundStyle(.white)
            content
        }
        .clipShape(.card)
        .card(padding: 0)
    }
}

/// A moon as it looks on one day, lit from the right while it grows.
struct MoonDisc: View {
    let moon: Moon
    let day: Int
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.14))
            LitMoon(age: moon.age(on: day)).fill(Color(red: 0.96, green: 0.95, blue: 0.88))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The lit part of a moon. An age of 0 is new and 0.5 is full.
private struct LitMoon: Shape {
    let age: Double

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let side: CGFloat = age < 0.5 ? 1 : -1
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addHalfEllipse(around: center, width: side * radius, height: radius)
        path.addHalfEllipse(around: center, width: side * radius * cos(2 * .pi * age), height: -radius)
        path.closeSubpath()
        return path
    }
}

private extension Path {
    /// From one end of the upright line through the centre to the other,
    /// bulging sideways by the width.
    mutating func addHalfEllipse(around center: CGPoint, width: CGFloat, height: CGFloat) {
        let bend: CGFloat = 0.5523
        addCurve(to: CGPoint(x: center.x + width, y: center.y),
                 control1: CGPoint(x: center.x + width * bend, y: center.y - height),
                 control2: CGPoint(x: center.x + width, y: center.y - height * bend))
        addCurve(to: CGPoint(x: center.x, y: center.y + height),
                 control1: CGPoint(x: center.x + width, y: center.y + height * bend),
                 control2: CGPoint(x: center.x + width * bend, y: center.y + height))
    }
}
