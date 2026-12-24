//
//  HelpGlossaryView.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import SwiftUI

// MARK: - Help & Glossary

/// A friendly, TTRPG-flavored reference section explaining Quill's data model
/// and key concepts. Accessible from campaign settings or sidebar.
///
/// To add to the sidebar, add a new case to SidebarDestination:
///   case help
/// And add to the sidebar list:
///   Label("Help", systemImage: "questionmark.circle")
///       .tag(SidebarDestination.help)

struct SectionCard<Content: View>: View {
    var title: String? = nil
    var icon: String? = nil
    var accentColor: Color? = nil
    var headerAccessory: AnyView? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        GroupBox {
            content()
        } label: {
            if let title {
                Label(title, systemImage: icon ?? "square.text.square")
                    .foregroundStyle(accentColor ?? .primary)
            }
        }
    }
}

struct HelpGlossaryView: View {
    @State private var hintManager = HintManager()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: QuillTheme.sectionSpacing) {
                // Header
                VStack(alignment: .leading, spacing: 6) {
                    Text("How Quill Works")
                        .font(.title2.weight(.bold))
                    Text("A quick guide to the building blocks of your campaign.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                }
                .padding(.top, 16)

                // Concepts
                glossaryCard(
                    title: "Properties",
                    icon: "number",
                    accentColor: .blue,
                    content: """
                    Properties are the atoms of your data — individual fields like "Strength," "Hit Points," or "Faction Name."

                    Each property has a type that determines how it behaves:
                    • **Number** — Numeric values with optional soft bounds (e.g., 1–20)
                    • **Text** — Free-form text; can be tagged as mechanically significant
                    • **Boolean** — Yes/No toggles
                    • **Die Value** — A die type and quantity (e.g., 2d6)
                    • **Enumeration** — A pick-list of options you define
                    • **Track** — A fillable progress bar with a set number of segments
                    • **Reference** — A link to another entity in your campaign
                    • **Multi-Reference** — Links to multiple entities
                    • **Computed** — Auto-calculated from other properties using a formula
                    """
                )

                glossaryCard(
                    title: "Trait Groups",
                    icon: "square.stack.3d.up",
                    accentColor: .indigo,
                    content: """
                    Think of a trait group as a **section on a character sheet**. It's a named collection of properties that you define once and reuse across entity types.

                    For example, a "Physical Attributes" trait group might contain Strength, Dexterity, and Constitution. You create it once, then attach it to your Characters entity type, your NPCs entity type, or both.

                    Each trait group has a **visibility** setting that controls what players see when you share via P2P:
                    • **Party Visible** — Players can see this section
                    • **GM Only** — Hidden from players by default; you can reveal it dramatically during a session
                    • **Private** — Never shared, even when you push to players
                    """
                )

                glossaryCard(
                    title: "Entity Types & Instances",
                    icon: "folder",
                    accentColor: .orange,
                    content: """
                    An **entity type** is a template — like "Character," "Location," "Ship," or "Faction." You build entity types by attaching trait groups to them. A Character type might use "Abilities" + "Vitals" + "Description" trait groups.

                    An **entity instance** is a specific thing created from that template — "Kael the Wanderer" is an instance of the Character type. When you create an instance, it gets all the properties from the attached trait groups, ready for you to fill in.

                    You can also add **inline properties** directly to an entity type for fields unique to that type.
                    """
                )

                glossaryCard(
                    title: "Calendar & Events",
                    icon: "calendar",
                    accentColor: .green,
                    content: """
                    The calendar is the beating heart of your campaign's timeline. You can design it however you wish — custom months, day counts, and week lengths — or use the Gregorian calendar as a starting point.

                    **Events** are pinned to dates on your calendar. Use them for session notes, narrative milestones, combat encounters, or anything worth recording. Each event can be tagged with an **event type** (Narrative, Session, Combat, etc.) and linked to the entities involved.

                    Set a **current date** on the calendar and advance it as your game progresses. The current date appears on the dashboard and sidebar for quick reference.
                    """
                )

                glossaryCard(
                    title: "Clocks",
                    icon: "clock.fill",
                    accentColor: .red,
                    content: """
                    Clocks are progress trackers inspired by Forged in the Dark games. Each clock has a set number of segments that you fill as your story evolves.

                    What makes Quill's clocks special: each segment is filled as either a **success** or a **failure**. This lets you track not just progress, but the *quality* of that progress — a faction might be gaining power, but through increasingly desperate means.

                    Use clocks for villain plans, investigation progress, faction influence, countdowns, or any ongoing development you want to track visually.
                    """
                )

                glossaryCard(
                    title: "Sharing (P2P)",
                    icon: "antenna.radiowaves.left.and.right",
                    accentColor: .purple,
                    content: """
                    Quill lets you share your campaign with players at the table over peer-to-peer connections. Here's how it works:

                    **As the GM:** Start a sharing session, and players nearby can find and join it. When you're ready, tap "Push to Table" to send a snapshot of your campaign to all connected players.

                    **What players see:** A read-only view of your campaign, filtered by visibility settings. Private and GM-Only trait groups are hidden. You control the moment of reveal.

                    **Dramatic reveals:** Use the Reveal feature to change a trait group's visibility and push the update — perfect for the moment players discover an NPC's true motives.

                    Push updates are intentional, not automatic. Players see exactly what you want, when you want.
                    """
                )

                // Reset hints button
                VStack(spacing: 8) {
                    Divider()
                    Button {
                        hintManager.resetAll()
                    } label: {
                        Label("Show All Hints Again", systemImage: "lightbulb")
                            .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Text("Re-enables the contextual hints throughout the app.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.top, 8)

                Spacer(minLength: 40)
            }
            .padding(.horizontal, QuillTheme.pageInset)
        }
        .navigationTitle("Help")
        .background(QuillTheme.canvasBackground)
    }

    // MARK: - Glossary Card

    @ViewBuilder
    private func glossaryCard(title: String, icon: String, accentColor: Color, content: String) -> some View {
        SectionCard(title: title, icon: icon, accentColor: accentColor) {
            Text(try! AttributedString(markdown: content))
                .font(.subheadline)
                .lineSpacing(3)
                .foregroundStyle(.primary.opacity(0.85))
        }
    }
}
