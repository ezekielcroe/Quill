import SwiftUI

/// How much of something is left or gained: a mark for each when there are
/// few enough to take in at once, and a bar when there are more.
struct Meter: View {
    let amount: Int
    let limit: Int
    let tint: Color

    private static let mostMarks = 12

    var body: some View {
        Group {
            if limit <= Self.mostMarks {
                HStack(spacing: 4) {
                    ForEach(0..<max(limit, 0), id: \.self) { index in
                        DieShape(die: .d8)
                            .fill(index < amount ? tint : tint.opacity(0.18))
                            .frame(maxWidth: 12)
                            .aspectRatio(1, contentMode: .fit)
                    }
                }
            } else {
                Capsule()
                    .fill(tint.opacity(0.18))
                    .overlay(alignment: .leading) {
                        GeometryReader { bar in
                            Capsule().fill(tint).frame(width: bar.size.width * min(max(Double(amount) / Double(limit), 0), 1))
                        }
                    }
                    .frame(height: 6)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}
