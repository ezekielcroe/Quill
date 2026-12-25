import SwiftUI

/// Progress drawn as a die seen from above. Each step of a track is a facet,
/// and filling one lights it.
struct FacetGauge: View {
    let filled: Int
    let total: Int
    let tint: Color
    let size: CGFloat
    /// Fills up to a facet when it is tapped, for a gauge with room to aim.
    var onPick: ((Int) -> Void)?

    var body: some View {
        ZStack {
            ForEach(0..<total, id: \.self) { index in
                let facet = Facet(index: index, total: total)
                facet
                    .fill(tint.opacity(0.16))
                    .overlay { facet.fill(shade(of: index)).opacity(index < filled ? 1 : 0) }
                    .contentShape(facet)
                    .onTapGesture { onPick?(index) }
                    .allowsHitTesting(onPick != nil)
            }
            FacetEdges(total: total)
                .stroke(Color.panel, style: .rounded(total > 12 ? 1 : max(size / 30, 1.5)))
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.15), value: filled)
        .accessibilityHidden(true)
    }

    /// Lit from the top left, so that neighbouring facets differ.
    private func shade(of index: Int) -> Color {
        let angle = 2 * Double.pi * (Double(index) + 0.5) / Double(total)
        let light = cos(angle + .pi / 4)
        return light > 0 ? tint.mix(with: .white, by: light * 0.26) : tint.mix(with: .black, by: -light * 0.22)
    }
}

/// One wedge, from the centre to the rim.
nonisolated struct Facet: Shape {
    let index: Int
    let total: Int

    /// Tracks with one or two steps still need three sides to be a shape.
    static func sidesPerFacet(of total: Int) -> Int { total >= 3 ? 1 : total == 2 ? 2 : 3 }

    func path(in rect: CGRect) -> Path {
        let each = Self.sidesPerFacet(of: total)
        let sides = total * each
        return Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.midY))
            for corner in (index * each)...((index + 1) * each) {
                path.addLine(to: Polygon.corner(corner, of: sides, in: rect))
            }
            path.closeSubpath()
        }
    }
}

/// The lines between the facets.
private nonisolated struct FacetEdges: Shape {
    let total: Int

    func path(in rect: CGRect) -> Path {
        let each = Facet.sidesPerFacet(of: total)
        return Path { path in
            guard total > 1 else { return }
            for index in 0..<total {
                path.move(to: CGPoint(x: rect.midX, y: rect.midY))
                path.addLine(to: Polygon.corner(index * each, of: total * each, in: rect))
            }
        }
    }
}
