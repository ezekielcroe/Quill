//
//  HintManager.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI

// MARK: - Hint Manager

/// Tracks which contextual hints have been dismissed by the user.
/// Backed by @AppStorage so hints persist across launches but
/// only show once per hint key.
@Observable
final class HintManager {
    /// Storage keys — one per hint location.
    enum HintKey: String, CaseIterable {
        case traitGroups = "hint_traitGroups"
        case entityTypes = "hint_entityTypes"
        case calendar = "hint_calendar"
        case clocks = "hint_clocks"
        case properties = "hint_properties"
        case sharing = "hint_sharing"
        case entityDetail = "hint_entityDetail"
    }

    /// Check whether a hint should be shown.
    func shouldShow(_ key: HintKey) -> Bool {
        !UserDefaults.standard.bool(forKey: key.rawValue)
    }

    /// Dismiss a hint permanently.
    func dismiss(_ key: HintKey) {
        UserDefaults.standard.set(true, forKey: key.rawValue)
    }

    /// Reset all hints (useful for testing or a "Show hints again" setting).
    func resetAll() {
        for key in HintKey.allCases {
            UserDefaults.standard.removeObject(forKey: key.rawValue)
        }
    }
}

// MARK: - Hint Banner

/// A dismissable contextual hint banner shown once per location.
/// Appears with a subtle warm background and an info icon.
/// Disappears permanently when the user taps "Got it."
///
/// Usage:
/// ```
/// HintBanner(
///     key: .traitGroups,
///     message: "Trait groups are reusable collections of properties..."
/// )
/// ```
struct HintBanner: View {
    let key: HintManager.HintKey
    let message: String
    var icon: String = "lightbulb.fill"

    @State private var hintManager = HintManager()
    @State private var isVisible: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if isVisible && hintManager.shouldShow(key) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(QuillTheme.goldAccent)
                    .frame(width: 24)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 6) {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(.primary.opacity(0.8))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            isVisible = false
                        }
                        hintManager.dismiss(key)
                    } label: {
                        Text("Got it")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(QuillTheme.goldAccent)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 0)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(QuillTheme.goldAccent.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(QuillTheme.goldAccent.opacity(0.2), lineWidth: 0.5)
            )
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

// MARK: - Predefined Hint Messages

extension HintBanner {
    /// Convenience initializers for each standard hint location.

    static var traitGroups: HintBanner {
        HintBanner(
            key: .traitGroups,
            message: "Trait groups are reusable collections of properties — think of them as sections on a character sheet. Create groups like \"Abilities,\" \"Skills,\" or \"Ship Systems,\" then attach them to entity types."
        )
    }

    static var entityTypes: HintBanner {
        HintBanner(
            key: .entityTypes,
            message: "Entity types are templates for the things in your world — Characters, Locations, Factions, Items. Each type is built from trait groups, and you create instances from these templates."
        )
    }

    static var calendar: HintBanner {
        HintBanner(
            key: .calendar,
            message: "The calendar tracks the passage of time in your campaign. Set a current date and advance it as your game progresses. Pin events to dates for session notes and narrative record-keeping.",
            icon: "calendar"
        )
    }

    static var clocks: HintBanner {
        HintBanner(
            key: .clocks,
            message: "Clocks track progress toward outcomes — a villain's plan advancing, a countdown to disaster, or a faction gaining influence. Fill segments with success or failure as your story unfolds.",
            icon: "clock.fill"
        )
    }

    static var properties: HintBanner {
        HintBanner(
            key: .properties,
            message: "Properties are the building blocks of trait groups. Choose from types like numbers, text, booleans, dice values, enumerations, tracks, and references to other entities."
        )
    }

    static var sharing: HintBanner {
        HintBanner(
            key: .sharing,
            message: "Share your campaign with players at the table over peer-to-peer. You control what's visible — push updates when you're ready for players to see changes.",
            icon: "antenna.radiowaves.left.and.right"
        )
    }

    static var entityDetail: HintBanner {
        HintBanner(
            key: .entityDetail,
            message: "This is where you fill in the details for each entity. Edit property values directly — changes save automatically. Use the menu to duplicate or retire entities.",
            icon: "pencil"
        )
    }
}
