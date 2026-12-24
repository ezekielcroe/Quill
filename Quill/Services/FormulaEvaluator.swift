import Foundation

// MARK: - Formula Evaluator

/// Evaluates computed-property formulas.
///
/// Storage form (rename-safe):   floor(({prop:8F3A...-UUID} - 10) / 2)
/// Editor display form:          floor(({Strength} - 10) / 2)
///
/// `translateToStorage` / `translateToDisplay` convert between them
/// against a definition list; unresolvable names fail loudly at edit time
/// instead of silently at render time.
enum FormulaEvaluator {

    enum EvalError: Error, LocalizedError, Equatable {
        case emptyFormula
        case unknownProperty(String)
        case nonNumericProperty(String)
        case circularReference(String)
        case divisionByZero
        case syntaxError(String)
        case unknownFunction(String)

        var errorDescription: String? {
            switch self {
            case .emptyFormula: "Empty formula"
            case .unknownProperty(let name): "Unknown property: \(name)"
            case .nonNumericProperty(let name): "'\(name)' is not a number property"
            case .circularReference(let name): "Circular reference through '\(name)'"
            case .divisionByZero: "Division by zero"
            case .syntaxError(let detail): "Syntax error: \(detail)"
            case .unknownFunction(let name): "Unknown function: \(name)"
            }
        }
    }

    private static let storageTokenPattern = #"\{prop:([0-9A-Fa-f-]{36})\}"#
    private static let displayTokenPattern = #"\{([^{}:]+)\}"#

    // MARK: - Evaluation

    /// Evaluate a storage-form formula for an entity. Computed references
    /// to other computed properties resolve recursively with cycle
    /// detection.
    static func evaluate(
        formula: String,
        entity: EntityInstance,
        visitedDefinitionIDs: Set<UUID> = []
    ) -> Result<Double, EvalError> {
        let trimmed = formula.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .failure(.emptyFormula) }
        guard let entityType = entity.entityType else { return .failure(.unknownProperty("(no entity type)")) }

        let definitions = entityType.allPropertyDefinitions
        let definitionsByID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })

        // Resolve {prop:UUID} tokens to numeric literals.
        guard let regex = try? NSRegularExpression(pattern: storageTokenPattern) else {
            return .failure(.syntaxError("Invalid token pattern"))
        }
        var resolved = trimmed
        let nsRange = NSRange(resolved.startIndex..<resolved.endIndex, in: resolved)
        let matches = regex.matches(in: resolved, range: nsRange)

        for match in matches.reversed() {
            guard let idRange = Range(match.range(at: 1), in: resolved),
                  let propID = UUID(uuidString: String(resolved[idRange])) else {
                return .failure(.syntaxError("Malformed property token"))
            }
            guard let def = definitionsByID[propID] else {
                return .failure(.unknownProperty(String(propID.uuidString.prefix(8))))
            }

            let numericValue: Double
            switch def.propertyType {
            case .number:
                numericValue = entity.value(for: def)?.numberValue ?? def.defaultNumberValue ?? 0
            case .computed:
                guard !visitedDefinitionIDs.contains(def.id) else {
                    return .failure(.circularReference(def.name))
                }
                guard let nested = def.formula else {
                    return .failure(.nonNumericProperty(def.name))
                }
                switch evaluate(formula: nested, entity: entity,
                                visitedDefinitionIDs: visitedDefinitionIDs.union([def.id])) {
                case .success(let v): numericValue = v
                case .failure(let e): return .failure(e)
                }
            default:
                return .failure(.nonNumericProperty(def.name))
            }

            let fullRange = Range(match.range, in: resolved)!
            resolved.replaceSubrange(fullRange, with: "(\(numericValue))")
        }

        var parser = ExpressionParser(input: resolved)
        do {
            let result = try parser.parseExpression()
            parser.skipWhitespace()
            guard parser.isAtEnd else {
                return .failure(.syntaxError("Unexpected characters after expression"))
            }
            return .success(result)
        } catch let error as EvalError {
            return .failure(error)
        } catch {
            return .failure(.syntaxError(error.localizedDescription))
        }
    }

    static func displayString(formula: String, entity: EntityInstance) -> String {
        switch evaluate(formula: formula, entity: entity) {
        case .success(let value):
            return value == value.rounded(.down) ? String(Int(value)) : String(format: "%.1f", value)
        case .failure(let error):
            return "⚠ \(error.localizedDescription)"
        }
    }

    // MARK: - Storage ↔ Display Translation

    /// Editor input `{Strength}` → storage `{prop:UUID}`.
    /// Fails on names that don't resolve, so bad references never persist.
    static func translateToStorage(
        displayFormula: String,
        definitions: [PropertyDefinition]
    ) -> Result<String, EvalError> {
        guard let regex = try? NSRegularExpression(pattern: displayTokenPattern) else {
            return .failure(.syntaxError("Invalid token pattern"))
        }
        var result = displayFormula
        let nsRange = NSRange(result.startIndex..<result.endIndex, in: result)
        for match in regex.matches(in: result, range: nsRange).reversed() {
            guard let nameRange = Range(match.range(at: 1), in: result) else { continue }
            let name = String(result[nameRange]).trimmingCharacters(in: .whitespaces)
            guard let def = definitions.first(where: {
                $0.name.compare(name, options: .caseInsensitive) == .orderedSame
            }) else {
                return .failure(.unknownProperty(name))
            }
            let fullRange = Range(match.range, in: result)!
            result.replaceSubrange(fullRange, with: "{prop:\(def.id.uuidString)}")
        }
        return .success(result)
    }

    /// Storage `{prop:UUID}` → display `{Strength}` for editing.
    /// Unresolvable IDs render as `{missing}` so breakage is visible.
    static func translateToDisplay(
        storageFormula: String,
        definitions: [PropertyDefinition]
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: storageTokenPattern) else {
            return storageFormula
        }
        let definitionsByID = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
        var result = storageFormula
        let nsRange = NSRange(result.startIndex..<result.endIndex, in: result)
        for match in regex.matches(in: result, range: nsRange).reversed() {
            guard let idRange = Range(match.range(at: 1), in: result),
                  let propID = UUID(uuidString: String(result[idRange])),
                  let fullRange = Range(match.range, in: result) else { continue }
            let name = definitionsByID[propID]?.name ?? "missing"
            result.replaceSubrange(fullRange, with: "{\(name)}")
        }
        return result
    }

    // MARK: - Parser (recursive descent, unchanged grammar)

    private struct ExpressionParser {
        var input: String
        var index: String.Index

        init(input: String) {
            self.input = input
            self.index = input.startIndex
        }

        var isAtEnd: Bool { index >= input.endIndex }
        var currentChar: Character? { isAtEnd ? nil : input[index] }

        mutating func advance() {
            if !isAtEnd { index = input.index(after: index) }
        }

        mutating func skipWhitespace() {
            while let c = currentChar, c.isWhitespace { advance() }
        }

        mutating func parseExpression() throws -> Double {
            var result = try parseTerm()
            skipWhitespace()
            while let c = currentChar, c == "+" || c == "-" {
                advance()
                let right = try parseTerm()
                result = c == "+" ? result + right : result - right
                skipWhitespace()
            }
            return result
        }

        mutating func parseTerm() throws -> Double {
            var result = try parseUnary()
            skipWhitespace()
            while let c = currentChar, c == "*" || c == "/" {
                advance()
                let right = try parseUnary()
                if c == "/" {
                    guard right != 0 else { throw EvalError.divisionByZero }
                    result /= right
                } else {
                    result *= right
                }
                skipWhitespace()
            }
            return result
        }

        mutating func parseUnary() throws -> Double {
            skipWhitespace()
            if let c = currentChar {
                if c == "-" { advance(); return -(try parseUnary()) }
                if c == "+" { advance(); return try parseUnary() }
            }
            return try parsePrimary()
        }

        mutating func parsePrimary() throws -> Double {
            skipWhitespace()
            guard let c = currentChar else {
                throw EvalError.syntaxError("Unexpected end of expression")
            }
            if c == "(" {
                advance()
                let result = try parseExpression()
                skipWhitespace()
                guard currentChar == ")" else {
                    throw EvalError.syntaxError("Missing closing parenthesis")
                }
                advance()
                return result
            }
            if c.isNumber || c == "." { return try parseNumber() }
            if c.isLetter { return try parseFunctionCall() }
            throw EvalError.syntaxError("Unexpected character: '\(c)'")
        }

        mutating func parseNumber() throws -> Double {
            var numStr = ""
            while let c = currentChar, c.isNumber || c == "." {
                numStr.append(c)
                advance()
            }
            guard let value = Double(numStr) else {
                throw EvalError.syntaxError("Invalid number: \(numStr)")
            }
            return value
        }

        mutating func parseFunctionCall() throws -> Double {
            var name = ""
            while let c = currentChar, c.isLetter || c.isNumber || c == "_" {
                name.append(c)
                advance()
            }
            skipWhitespace()
            guard currentChar == "(" else {
                throw EvalError.syntaxError("Expected '(' after function name '\(name)'")
            }
            advance()

            var args: [Double] = []
            skipWhitespace()
            if currentChar != ")" {
                args.append(try parseExpression())
                skipWhitespace()
                while currentChar == "," {
                    advance()
                    args.append(try parseExpression())
                    skipWhitespace()
                }
            }
            guard currentChar == ")" else {
                throw EvalError.syntaxError("Missing ')' after function arguments")
            }
            advance()
            return try applyFunction(name: name.lowercased(), args: args)
        }

        func applyFunction(name: String, args: [Double]) throws -> Double {
            func requireArgs(_ n: Int) throws {
                guard args.count == n else {
                    throw EvalError.syntaxError("\(name)() takes \(n) argument\(n == 1 ? "" : "s")")
                }
            }
            switch name {
            case "floor": try requireArgs(1); return Foundation.floor(args[0])
            case "ceil": try requireArgs(1); return Foundation.ceil(args[0])
            case "round": try requireArgs(1); return Foundation.round(args[0])
            case "abs": try requireArgs(1); return Swift.abs(args[0])
            case "min": try requireArgs(2); return Swift.min(args[0], args[1])
            case "max": try requireArgs(2); return Swift.max(args[0], args[1])
            default: throw EvalError.unknownFunction(name)
            }
        }
    }
}
