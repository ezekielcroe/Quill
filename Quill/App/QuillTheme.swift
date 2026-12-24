//
//  QuillTheme.swift
//  Quill
//
//  Redesigned for a dense, information-forward aesthetic.
//  System colors, tight spacing, minimal chrome.
//

import SwiftUI

// MARK: - Quill Theme

/// Centralized design tokens for Quill.
/// Dense, information-forward: tight padding, system colors, minimal decoration.
enum QuillTheme {

    // MARK: - Colors

    /// Card/surface background — uses system defaults, no custom tinting.
    static var cardSurface: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemGroupedBackground)
        #endif
    }

    /// Subtle border for card outlines.
    static var cardBorder: Color {
        Color.primary.opacity(0.08)
    }

    /// The view background behind cards.
    static var canvasBackground: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor)
        #else
        Color(uiColor: .systemGroupedBackground)
        #endif
    }

    /// Muted accent for section headers and labels.
    static var sectionLabel: Color {
        .secondary
    }

    // MARK: - Legacy color aliases (keep existing callsites working)

    static let warmBorder = cardBorder
    static let accentBar = Color.accentColor.opacity(0.4)
    static let goldAccent = Color.accentColor
    static let cardShadow = Color.clear // shadows removed for dense UI

    static var warmCardBackground: Color { cardSurface }
    static var parchment: Color { cardSurface }
    static var parchmentDark: Color { cardSurface }

    // MARK: - Spacing (tightened for dense layout)

    /// Card internal padding — compact.
    static let cardPaddingH: CGFloat = 12
    static let cardPaddingV: CGFloat = 10

    /// Card corner radius — subtle.
    static let cardRadius: CGFloat = 6

    /// Section spacing between cards.
    static let sectionSpacing: CGFloat = 10

    /// Page-level horizontal padding.
    static let pageInset: CGFloat = 14

    /// Property row vertical padding — tight.
    static let propertyRowPaddingV: CGFloat = 6

    // MARK: - Typography

    /// Section card header font.
    static let cardHeaderFont: Font = .caption.weight(.semibold)

    /// Property label font.
    static let propertyLabelFont: Font = .subheadline

    /// Body text within cards.
    static let cardBodyFont: Font = .subheadline

    /// Small metadata text.
    static let metadataFont: Font = .caption

    // MARK: - Shadows (disabled for dense UI)

    static func cardShadowModifier() -> some ViewModifier {
        CardShadowModifier()
    }
}

// MARK: - Card Shadow Modifier (minimal for dense)

struct CardShadowModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
        // No shadow — dense UIs rely on borders and background contrast
    }
}

// MARK: - Adaptive Background Modifier

struct ParchmentBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(QuillTheme.cardSurface)
    }
}

extension View {
    func parchmentBackground() -> some View {
        modifier(ParchmentBackground())
    }

    func quillCardShadow() -> some View {
        modifier(CardShadowModifier())
    }
}
