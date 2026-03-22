//
//  QuillTheme.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI

// MARK: - Quill Theme

/// Centralized design tokens for Quill's warm, journal-inspired aesthetic.
/// Use these instead of raw Color/Font values throughout the app.
enum QuillTheme {

    // MARK: - Colors

    /// Warm parchment background for cards and surfaces.
    static let cardBackground = Color("CardBackground", bundle: nil)

    /// Fallback card background computed from system colors.
    /// Use this directly — it adapts to light/dark mode.
    static var warmCardBackground: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemGroupedBackground)
        #endif
    }

    /// A subtle warm tint for card surfaces — parchment in light mode, warm dark in dark mode.
    static var parchment: Color {
        Color(.sRGB, red: 0.97, green: 0.95, blue: 0.91, opacity: 1.0)
    }

    static var parchmentDark: Color {
        Color(.sRGB, red: 0.16, green: 0.15, blue: 0.14, opacity: 1.0)
    }

    /// Adaptive parchment that switches between light/dark.
    static var cardSurface: Color {
        #if os(macOS)
        Color(nsColor: .controlBackgroundColor)
        #else
        Color(uiColor: .secondarySystemGroupedBackground)
        #endif
    }

    /// Warm brown accent for borders and decorative elements.
    static let warmBorder = Color(.sRGB, red: 0.72, green: 0.65, blue: 0.55, opacity: 0.3)

    /// Darker warm brown for left accent bars on cards.
    static let accentBar = Color(.sRGB, red: 0.62, green: 0.52, blue: 0.38, opacity: 0.6)

    /// Muted gold for highlights and special elements.
    static let goldAccent = Color(.sRGB, red: 0.76, green: 0.63, blue: 0.36, opacity: 1.0)

    /// Subtle shadow color.
    static let cardShadow = Color.black.opacity(0.06)

    /// The view background behind cards (slightly warm-tinted).
    static var canvasBackground: Color {
        #if os(macOS)
        Color(nsColor: .windowBackgroundColor).opacity(0.5)
        #else
        Color(uiColor: .systemGroupedBackground)
        #endif
    }

    // MARK: - Spacing

    /// Card internal padding — generous to avoid cramped feel.
    static let cardPaddingH: CGFloat = 20
    static let cardPaddingV: CGFloat = 16

    /// Card corner radius.
    static let cardRadius: CGFloat = 12

    /// Standard section spacing between cards.
    static let sectionSpacing: CGFloat = 16

    /// Page-level horizontal padding (content inset from edges).
    static let pageInset: CGFloat = 24

    /// Property row vertical padding.
    static let propertyRowPaddingV: CGFloat = 10

    // MARK: - Typography

    /// Section card header font — slightly larger, weighted for warmth.
    static let cardHeaderFont: Font = .subheadline.weight(.bold)

    /// Property label font.
    static let propertyLabelFont: Font = .subheadline

    /// Body text within cards.
    static let cardBodyFont: Font = .subheadline

    /// Small metadata text.
    static let metadataFont: Font = .caption

    // MARK: - Shadows

    /// Subtle depth shadow for cards.
    static func cardShadowModifier() -> some ViewModifier {
        CardShadowModifier()
    }
}

// MARK: - Card Shadow Modifier

struct CardShadowModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .shadow(
                color: colorScheme == .dark
                    ? Color.black.opacity(0.2)
                    : Color.black.opacity(0.04),
                radius: colorScheme == .dark ? 4 : 8,
                x: 0,
                y: colorScheme == .dark ? 1 : 2
            )
    }
}

// MARK: - Adaptive Parchment Modifier

/// Applies the parchment background that adapts to light/dark mode.
struct ParchmentBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                colorScheme == .dark
                    ? QuillTheme.parchmentDark
                    : QuillTheme.parchment
            )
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