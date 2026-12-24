import Testing
import Foundation
import SwiftData
@testable import Quill

// MARK: - FormulaEvaluator

@MainActor
@Suite("FormulaEvaluator")
struct FormulaEvaluatorTests {

    /// Entity with Strength=14 (number), Bonus=3 (number), Mod (computed),
    /// Doubled (computed referencing Mod).
    private func makeFixture() throws -> (ModelContext, EntityInstance, [String: PropertyDefinition]) {
        let container = try QuillContainer.makeInMemory()
        let context = container.mainContext

        let campaign = Campaign(name: "Test")
        context.insert(campaign)

        let group = TraitGroup(name: "Stats")
        group.campaign = campaign
        context.insert(group)

        let strength = PropertyDefinition(name: "Strength", type: .number)
        strength.traitGroup = group
        let bonus = PropertyDefinition(name: "Bonus", type: .number)
        bonus.traitGroup = group
        let mod = PropertyDefinition(name: "Mod", type: .computed)
        mod.traitGroup = group
        mod.formula = "floor(({prop:\(strength.id.uuidString)} - 10) / 2)"
        let doubled = PropertyDefinition(name: "Doubled", type: .computed)
        doubled.traitGroup = group
        doubled.formula = "{prop:\(mod.id.uuidString)} * 2"
        for def in [strength, bonus, mod, doubled] { context.insert(def) }

        let type = EntityType(name: "Character")
        type.campaign = campaign
        context.insert(type)
        type.attach(group)

        let entity = EntityInstance(name: "Bram", entityType: type, campaign: campaign)
        context.insert(entity)
        entity.getOrCreateValue(for: strength).numberValue = 14
        entity.getOrCreateValue(for: bonus).numberValue = 3

        return (context, entity, ["strength": strength, "bonus": bonus, "mod": mod, "doubled": doubled])
    }

    @Test func plainArithmetic() throws {
        let (_, entity, _) = try makeFixture()
        #expect(FormulaEvaluator.evaluate(formula: "2 + 3 * 4", entity: entity) == .success(14))
        #expect(FormulaEvaluator.evaluate(formula: "(2 + 3) * 4", entity: entity) == .success(20))
        #expect(FormulaEvaluator.evaluate(formula: "-5 + 2", entity: entity) == .success(-3))
        #expect(FormulaEvaluator.evaluate(formula: "min(3, max(1, 2))", entity: entity) == .success(2))
    }

    @Test func divisionByZero() throws {
        let (_, entity, _) = try makeFixture()
        #expect(FormulaEvaluator.evaluate(formula: "1 / 0", entity: entity) == .failure(.divisionByZero))
    }

    @Test func tokenResolution() throws {
        let (_, entity, defs) = try makeFixture()
        let formula = "{prop:\(defs["strength"]!.id.uuidString)} + {prop:\(defs["bonus"]!.id.uuidString)}"
        #expect(FormulaEvaluator.evaluate(formula: formula, entity: entity) == .success(17))
    }

    @Test func computedProperty() throws {
        let (_, entity, defs) = try makeFixture()
        #expect(FormulaEvaluator.evaluate(formula: defs["mod"]!.formula!, entity: entity) == .success(2))
    }

    @Test func nestedComputed() throws {
        let (_, entity, defs) = try makeFixture()
        #expect(FormulaEvaluator.evaluate(formula: defs["doubled"]!.formula!, entity: entity) == .success(4))
    }

    @Test func cycleDetection() throws {
        let (context, entity, defs) = try makeFixture()
        let a = PropertyDefinition(name: "A", type: .computed)
        let b = PropertyDefinition(name: "B", type: .computed)
        a.traitGroup = defs["strength"]!.traitGroup
        b.traitGroup = defs["strength"]!.traitGroup
        context.insert(a); context.insert(b)
        a.formula = "{prop:\(b.id.uuidString)} + 1"
        b.formula = "{prop:\(a.id.uuidString)} + 1"

        let result = FormulaEvaluator.evaluate(formula: a.formula!, entity: entity)
        guard case .failure(.circularReference) = result else {
            Issue.record("Expected circularReference, got \(result)")
            return
        }
    }

    @Test func missingDefaultTreatedAsZero() throws {
        let (context, entity, defs) = try makeFixture()
        let empty = PropertyDefinition(name: "Empty", type: .number)
        empty.traitGroup = defs["strength"]!.traitGroup
        context.insert(empty)
        let result = FormulaEvaluator.evaluate(formula: "{prop:\(empty.id.uuidString)} + 1", entity: entity)
        #expect(result == .success(1))
    }

    @Test func unknownTokenFails() throws {
        let (_, entity, _) = try makeFixture()
        let result = FormulaEvaluator.evaluate(formula: "{prop:\(UUID().uuidString)} + 1", entity: entity)
        guard case .failure(.unknownProperty) = result else {
            Issue.record("Expected unknownProperty, got \(result)")
            return
        }
    }

    @Test func translateDisplayToStorage() throws {
        let (_, entity, defs) = try makeFixture()
        let definitions = entity.entityType!.allPropertyDefinitions
        let result = FormulaEvaluator.translateToStorage(
            displayFormula: "floor(({Strength} - 10) / 2)",
            definitions: definitions
        )
        #expect(result == .success("floor(({prop:\(defs["strength"]!.id.uuidString)} - 10) / 2)"))
    }

    @Test func translateUnknownNameFailsLoudly() throws {
        let (_, entity, _) = try makeFixture()
        let result = FormulaEvaluator.translateToStorage(
            displayFormula: "{Charisma} + 1",
            definitions: entity.entityType!.allPropertyDefinitions
        )
        #expect(result == .failure(.unknownProperty("Charisma")))
    }

    @Test func translateStorageToDisplay() throws {
        let (_, entity, defs) = try makeFixture()
        let display = FormulaEvaluator.translateToDisplay(
            storageFormula: "{prop:\(defs["strength"]!.id.uuidString)} + {prop:\(UUID().uuidString)}",
            definitions: entity.entityType!.allPropertyDefinitions
        )
        #expect(display == "{Strength} + {missing}")
    }

    @Test func translationRoundTrip() throws {
        let (_, entity, _) = try makeFixture()
        let definitions = entity.entityType!.allPropertyDefinitions
        let display = "max({Strength}, {Bonus}) * 2"
        guard case .success(let storage) = FormulaEvaluator.translateToStorage(
            displayFormula: display, definitions: definitions
        ) else {
            Issue.record("Translation failed")
            return
        }
        #expect(FormulaEvaluator.translateToDisplay(storageFormula: storage, definitions: definitions) == display)
    }
}
