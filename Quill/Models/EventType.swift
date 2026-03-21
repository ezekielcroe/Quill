//
//  EventType.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 21/3/26.
//


import Foundation
import SwiftData

/// A GM-defined category for calendar events. Each campaign has its own set
/// of event types, seeded with defaults on creation.
///
/// Examples: "Narrative", "Session", "Combat", "Social", "Discovery"
@Model
final class EventType {
    var id: UUID = UUID()
    var name: String = ""
    var iconName: String = "calendar"
    var colorHex: String = "#F59E0B"
    var sortOrder: Int = 0

    // MARK: - Relationships

    var campaign: Campaign?

    // MARK: - Init

    init(name: String, iconName: String = "calendar", colorHex: String = "#F59E0B", sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }

    // MARK: - Presets

    /// Default event types seeded into new campaigns.
    static func defaultPresets() -> [EventType] {
        [
            EventType(name: "Narrative",  iconName: "book.pages",         colorHex: "#F59E0B", sortOrder: 0),
            EventType(name: "Session",    iconName: "note.text",          colorHex: "#3B82F6", sortOrder: 1),
            EventType(name: "Combat",     iconName: "burst.fill",         colorHex: "#EF4444", sortOrder: 2),
            EventType(name: "Social",     iconName: "person.2.fill",      colorHex: "#8B5CF6", sortOrder: 3),
            EventType(name: "Discovery",  iconName: "magnifyingglass",    colorHex: "#10B981", sortOrder: 4),
            EventType(name: "Downtime",   iconName: "moon.fill",          colorHex: "#6B7280", sortOrder: 5),
            EventType(name: "Lore",       iconName: "globe.americas",     colorHex: "#F97316", sortOrder: 6),
        ]
    }
}