import CoreImage.CIFilterBuiltins
import SwiftUI

/// A QR code, always dark on white with a clear border so any camera reads
/// it, in light and dark mode alike.
struct QRCode: View {
    let text: String
    let label: String

    var body: some View {
        if let image = Self.image(for: text) {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .padding(16)
                .background(.white, in: .rect(cornerRadius: 12))
                .accessibilityElement()
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isImage)
        }
    }

    static func image(for text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
