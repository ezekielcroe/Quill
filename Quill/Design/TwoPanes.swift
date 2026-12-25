import SwiftUI

/// Two views that share a screen, like facing pages. They sit side by side
/// when there is room, and one above the other when there isn't. A fold always
/// falls between them, whichever way the phone bends.
///
/// Both views stay the same ones when the layout changes, so bending the phone
/// never loses what the GM was typing.
struct TwoPanes: Layout {
    /// Each side needs this much, or they stack.
    var narrowest: CGFloat = 320
    /// The first view's part of the width, without a fold.
    var share: CGFloat = 0.5
    /// Between the two when they are side by side. A form leaves room at the
    /// edge of the screen, and none where it meets another view.
    var gap: CGFloat = 20
    var fold: Fold?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 360, height: 640))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let frames = frames(in: bounds.size) { subviews[0].height(forWidth: bounds.width) }
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    func isSideBySide(in size: CGSize) -> Bool {
        fold(crossing: size)?.isUpright ?? (size.width >= narrowest * 2)
    }

    /// The fold, if there is something on both sides of it.
    private func fold(crossing size: CGSize) -> Fold? {
        guard let fold else { return nil }
        let strip = fold.strip
        let crosses = fold.isUpright ? strip.minX > 0 && strip.maxX < size.width : strip.minY > 0 && strip.maxY < size.height
        return crosses ? fold : nil
    }

    /// - Parameter firstHeight: What the first view would like when it is on top.
    func frames(in size: CGSize, firstHeight: () -> CGFloat) -> [CGRect] {
        let strip = fold(crossing: size)?.strip
        if isSideBySide(in: size) {
            let middle = min(max(size.width * share, narrowest), size.width - narrowest)
            let firstEnd = strip?.minX ?? middle - gap / 2
            let secondStart = strip?.maxX ?? middle + gap / 2
            return [CGRect(x: 0, y: 0, width: firstEnd, height: size.height),
                    CGRect(x: secondStart, y: 0, width: size.width - secondStart, height: size.height)]
        }
        // The second view is a list, so it takes whatever is left and scrolls.
        let firstEnd = strip?.minY ?? min(firstHeight(), size.height * 0.62)
        let secondStart = strip?.maxY ?? firstEnd
        return [CGRect(x: 0, y: 0, width: size.width, height: firstEnd),
                CGRect(x: 0, y: secondStart, width: size.width, height: size.height - secondStart)]
    }
}
