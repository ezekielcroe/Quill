//
//  CampaignTemplate.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 22/3/26.
//


import Foundation
import SwiftData

// MARK: - Campaign Templates

/// Predefined schemas for common TTRPG genres.
/// Each template provides trait groups, entity types, and property definitions
/// that give new users a working starting point.
enum CampaignTemplate: String, CaseIterable, Identifiable {
    case fantasy = "Fantasy RPG"
    case scifi = "Sci-Fi"
    case horror = "Horror / Investigation"
    case blank = "Blank"

    var id: String { rawValue }

    var description: String {
        switch self {
        case .fantasy: "Characters with abilities and skills, locations, items, and factions. Great for D&D, Pathfinder, and similar games."
        case .scifi: "Crew members, ships, planets, and factions. Suited for Traveller, Stars Without Number, or homebrew sci-fi."
        case .horror: "Investigators, locations, clues, and organizations. Built for Call of Cthulhu, Delta Green, or mystery games."
        case .blank: "Start with a completely empty schema. Build everything from scratch."
        }
    }

    var iconName: String {
        switch self {
        case .fantasy: "shield.fill"
        case .scifi: "airplane"
        case .horror: "magnifyingglass"
        case .blank: "doc"
        }
    }

    var accentHex: String {
        switch self {
        case .fantasy: "#EAB308"
        case .scifi: "#3B82F6"
        case .horror: "#8B5CF6"
        case .blank: "#6B7280"
        }
    }

    // MARK: - Apply Template

    /// Insert the template's trait groups, entity types, and property definitions
    /// into the given campaign. Does nothing for .blank.
    func apply(to campaign: Campaign, context: ModelContext) {
        switch self {
        case .fantasy: applyFantasy(to: campaign, context: context)
        case .scifi: applySciFi(to: campaign, context: context)
        case .horror: applyHorror(to: campaign, context: context)
        case .blank: break
        }
    }

    // MARK: - Fantasy Template

    private func applyFantasy(to campaign: Campaign, context: ModelContext) {
        // Trait Groups
        let abilities = makeTraitGroup("Abilities", description: "Core ability scores", order: 0, campaign: campaign, context: context)
        makeProp("Strength", type: .number, order: 0, group: abilities, context: context, softMin: 1, softMax: 20)
        makeProp("Dexterity", type: .number, order: 1, group: abilities, context: context, softMin: 1, softMax: 20)
        makeProp("Constitution", type: .number, order: 2, group: abilities, context: context, softMin: 1, softMax: 20)
        makeProp("Intelligence", type: .number, order: 3, group: abilities, context: context, softMin: 1, softMax: 20)
        makeProp("Wisdom", type: .number, order: 4, group: abilities, context: context, softMin: 1, softMax: 20)
        makeProp("Charisma", type: .number, order: 5, group: abilities, context: context, softMin: 1, softMax: 20)

        let vitals = makeTraitGroup("Vitals", description: "Health and combat stats", order: 1, campaign: campaign, context: context)
        makeProp("Hit Points", type: .number, order: 0, group: vitals, context: context)
        makeProp("Armor Class", type: .number, order: 1, group: vitals, context: context)
        makeProp("Level", type: .number, order: 2, group: vitals, context: context, softMin: 1, softMax: 20)
        makeProp("Class", type: .text, order: 3, group: vitals, context: context, isTag: true)
        makeProp("Race", type: .text, order: 4, group: vitals, context: context, isTag: true)

        let description = makeTraitGroup("Description", description: "Appearance and personality", order: 2, campaign: campaign, context: context)
        makeProp("Appearance", type: .text, order: 0, group: description, context: context)
        makeProp("Personality", type: .text, order: 1, group: description, context: context)
        makeProp("Notes", type: .text, order: 2, group: description, context: context)

        let locationInfo = makeTraitGroup("Location Info", description: "Details about a place", order: 3, campaign: campaign, context: context)
        makeProp("Region", type: .text, order: 0, group: locationInfo, context: context, isTag: true)
        makeProp("Population", type: .text, order: 1, group: locationInfo, context: context)
        makeProp("Notable Features", type: .text, order: 2, group: locationInfo, context: context)
        makeProp("Secrets", type: .text, order: 3, group: locationInfo, context: context, visibility: .gmOnly)

        // Entity Types
        makeEntityType("Characters", icon: "person.fill", color: "#3B82F6", order: 0,
                       traitGroups: [abilities, vitals, description], campaign: campaign, context: context)
        makeEntityType("NPCs", icon: "person.2.fill", color: "#8B5CF6", order: 1,
                       traitGroups: [vitals, description], campaign: campaign, context: context)
        makeEntityType("Locations", icon: "mappin", color: "#22C55E", order: 2,
                       traitGroups: [locationInfo], campaign: campaign, context: context)
        makeEntityType("Items", icon: "shield.fill", color: "#EAB308", order: 3,
                       traitGroups: [description], campaign: campaign, context: context)
        makeEntityType("Factions", icon: "flag.fill", color: "#EF4444", order: 4,
                       traitGroups: [description], campaign: campaign, context: context)
    }

    // MARK: - Sci-Fi Template

    private func applySciFi(to campaign: Campaign, context: ModelContext) {
        let stats = makeTraitGroup("Stats", description: "Core character stats", order: 0, campaign: campaign, context: context)
        makeProp("Physique", type: .number, order: 0, group: stats, context: context, softMin: 1, softMax: 10)
        makeProp("Reflexes", type: .number, order: 1, group: stats, context: context, softMin: 1, softMax: 10)
        makeProp("Intellect", type: .number, order: 2, group: stats, context: context, softMin: 1, softMax: 10)
        makeProp("Presence", type: .number, order: 3, group: stats, context: context, softMin: 1, softMax: 10)

        let bio = makeTraitGroup("Bio", description: "Background and identity", order: 1, campaign: campaign, context: context)
        makeProp("Species", type: .text, order: 0, group: bio, context: context, isTag: true)
        makeProp("Role", type: .text, order: 1, group: bio, context: context, isTag: true)
        makeProp("Background", type: .text, order: 2, group: bio, context: context)
        makeProp("Notes", type: .text, order: 3, group: bio, context: context)

        let shipSystems = makeTraitGroup("Ship Systems", description: "Vessel capabilities", order: 2, campaign: campaign, context: context)
        makeProp("Hull Integrity", type: .track, order: 0, group: shipSystems, context: context, trackSegments: 8)
        makeProp("Shields", type: .track, order: 1, group: shipSystems, context: context, trackSegments: 6)
        makeProp("Ship Class", type: .text, order: 2, group: shipSystems, context: context, isTag: true)
        makeProp("Armament", type: .text, order: 3, group: shipSystems, context: context)

        let planetInfo = makeTraitGroup("Planet Info", description: "World details", order: 3, campaign: campaign, context: context)
        makeProp("Atmosphere", type: .text, order: 0, group: planetInfo, context: context, isTag: true)
        makeProp("Tech Level", type: .text, order: 1, group: planetInfo, context: context, isTag: true)
        makeProp("Population", type: .text, order: 2, group: planetInfo, context: context)
        makeProp("Points of Interest", type: .text, order: 3, group: planetInfo, context: context)

        makeEntityType("Crew", icon: "person.fill", color: "#3B82F6", order: 0,
                       traitGroups: [stats, bio], campaign: campaign, context: context)
        makeEntityType("Ships", icon: "airplane", color: "#F97316", order: 1,
                       traitGroups: [shipSystems, bio], campaign: campaign, context: context)
        makeEntityType("Planets", icon: "globe.americas", color: "#22C55E", order: 2,
                       traitGroups: [planetInfo], campaign: campaign, context: context)
        makeEntityType("Factions", icon: "flag.fill", color: "#8B5CF6", order: 3,
                       traitGroups: [bio], campaign: campaign, context: context)
    }

    // MARK: - Horror Template

    private func applyHorror(to campaign: Campaign, context: ModelContext) {
        let stats = makeTraitGroup("Investigator Stats", description: "Core investigator abilities", order: 0, campaign: campaign, context: context)
        makeProp("Awareness", type: .number, order: 0, group: stats, context: context, softMin: 1, softMax: 100)
        makeProp("Willpower", type: .number, order: 1, group: stats, context: context, softMin: 1, softMax: 100)
        makeProp("Fitness", type: .number, order: 2, group: stats, context: context, softMin: 1, softMax: 100)
        makeProp("Sanity", type: .track, order: 3, group: stats, context: context, trackSegments: 10)
        makeProp("Health", type: .track, order: 4, group: stats, context: context, trackSegments: 8)

        let profile = makeTraitGroup("Profile", description: "Identity and background", order: 1, campaign: campaign, context: context)
        makeProp("Occupation", type: .text, order: 0, group: profile, context: context, isTag: true)
        makeProp("Background", type: .text, order: 1, group: profile, context: context)
        makeProp("Connections", type: .text, order: 2, group: profile, context: context)
        makeProp("Notes", type: .text, order: 3, group: profile, context: context)

        let clueInfo = makeTraitGroup("Clue Details", description: "Evidence and findings", order: 2, campaign: campaign, context: context)
        makeProp("Found At", type: .text, order: 0, group: clueInfo, context: context, isTag: true)
        makeProp("Description", type: .text, order: 1, group: clueInfo, context: context)
        makeProp("Significance", type: .text, order: 2, group: clueInfo, context: context, visibility: .gmOnly)
        makeProp("Revealed", type: .boolean, order: 3, group: clueInfo, context: context)

        let locationDetails = makeTraitGroup("Location Details", description: "Place information", order: 3, campaign: campaign, context: context)
        makeProp("Type", type: .text, order: 0, group: locationDetails, context: context, isTag: true)
        makeProp("Description", type: .text, order: 1, group: locationDetails, context: context)
        makeProp("Hidden Details", type: .text, order: 2, group: locationDetails, context: context, visibility: .gmOnly)

        makeEntityType("Investigators", icon: "person.fill", color: "#3B82F6", order: 0,
                       traitGroups: [stats, profile], campaign: campaign, context: context)
        makeEntityType("NPCs", icon: "person.2.fill", color: "#6B7280", order: 1,
                       traitGroups: [profile], campaign: campaign, context: context)
        makeEntityType("Locations", icon: "mappin", color: "#22C55E", order: 2,
                       traitGroups: [locationDetails], campaign: campaign, context: context)
        makeEntityType("Clues", icon: "magnifyingglass", color: "#EAB308", order: 3,
                       traitGroups: [clueInfo], campaign: campaign, context: context)
        makeEntityType("Organizations", icon: "building.2", color: "#8B5CF6", order: 4,
                       traitGroups: [profile], campaign: campaign, context: context)
    }

    // MARK: - Helpers

    @discardableResult
    private func makeTraitGroup(_ name: String, description: String, order: Int,
                                campaign: Campaign, context: ModelContext) -> TraitGroup {
        let group = TraitGroup(name: name, description: description, sortOrder: order)
        group.campaign = campaign
        context.insert(group)
        return group
    }

    @discardableResult
    private func makeProp(_ name: String, type: PropertyType, order: Int,
                          group: TraitGroup, context: ModelContext,
                          softMin: Double? = nil, softMax: Double? = nil,
                          isTag: Bool = false, visibility: Visibility = .partyVisible,
                          trackSegments: Int? = nil) -> PropertyDefinition {
        let prop = PropertyDefinition(name: name, type: type, sortOrder: order, visibility: visibility)
        prop.softMin = softMin
        prop.softMax = softMax
        prop.isTag = isTag
        prop.trackSegments = trackSegments
        prop.traitGroup = group
        context.insert(prop)
        return prop
    }

    private func makeEntityType(_ name: String, icon: String, color: String, order: Int,
                                traitGroups: [TraitGroup], campaign: Campaign, context: ModelContext) {
        let type = EntityType(name: name, typeDescription: "", iconName: icon, colorHex: color, sortOrder: order)
        type.campaign = campaign
        type.traitGroupIDs = traitGroups.map(\.id)
        context.insert(type)
    }
}

// MARK: - EntityType convenience init (matches existing model)

private extension EntityType {
    convenience init(name: String, typeDescription: String, iconName: String, colorHex: String, sortOrder: Int) {
        self.init(name: name)
        self.typeDescription = typeDescription
        self.iconName = iconName
        self.colorHex = colorHex
        self.sortOrder = sortOrder
    }
}