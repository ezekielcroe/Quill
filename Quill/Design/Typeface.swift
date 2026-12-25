import SwiftUI

extension Font {
    /// For words the GM wrote, such as names, dates and notes. What Quill says
    /// itself stays in the system's own face, so the two are never confused.
    static func story(_ style: TextStyle, weight: Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}
