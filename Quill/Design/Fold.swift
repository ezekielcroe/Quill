import SwiftUI

/// Where a partly closed iPhone Duo bends, in the space of the view that
/// asked. Flat, or on any other device, there isn't one.
nonisolated struct Fold: Equatable {
    /// The strip to keep clear, with the room that fingers need around it.
    let strip: CGRect

    /// Side by side like a book, rather than one above the other like a laptop.
    var isUpright: Bool { strip.height > strip.width }
}

private nonisolated extension Fold {
    init?(in proxy: GeometryProxy) {
        guard #available(iOS 27.1, macOS 27.1, *),
              let region = proxy.reservedRegions(kind: .division).first else { return nil }
        self.init(strip: region.frame)
    }
}

extension View {
    /// Keeps up with the fold as the phone is bent and flattened.
    func readFold(_ fold: Binding<Fold?>) -> some View {
        onGeometryChange(for: Fold?.self) { Fold(in: $0) } action: { fold.wrappedValue = $0 }
    }
}
