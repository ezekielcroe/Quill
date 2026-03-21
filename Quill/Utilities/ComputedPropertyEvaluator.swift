//
//  ComputedPropertyEvaluator.swift
//  Quill
//
//  Created by Zhi Zheng Yeo on 21/3/26.
//


import Foundation

/// Evaluates formula expressions for computed properties.
/// Supports: +, -, *, /, parentheses, property references via {Name},
/// and functions: floor(), ceil(), round(), min(a,b), max(a,b), abs().
enum ComputedPropertyEvaluator {

    enum EvalError: Error, LocalizedError {
        case emptyFormula
        case unknownProperty(String)
        case nonNumericProperty(String)
        case divisionByZero
        case syntaxError(String)
        case unknownFunction(String)

        var errorDescription: String? {
            switch self {
            case .emptyFormula: return "Empty formula"
            case .unknownProperty(let name): return "Unknown property: \(name)"
            case .nonNumericProperty(let name): return "'\(name)' is not a number property"
            case .divisionByZero: return "Division by zero"
            case .syntaxError(let detail): return "Syntax error: \(detail)"
            case .unknownFunction(let name): return "Unknown function: \(name)"
            }
        }
    }

    /// Evaluate a formula for a given entity instance.
    /// Returns the computed Double value or an error.
    static func evaluate(
        formula: String,
        entity: EntityInstance,
        campaign: Campaign?
    ) -> Result<Double, EvalError> {
        let trimmed = formula.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return .failure(.emptyFormula) }

        // Step 1: Resolve all {PropertyName} references to their numeric values
        var resolved = trimmed
        let pattern = "\\{([^}]+)\\}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return .failure(.syntaxError("Invalid regex"))
        }

        let nsRange = NSRange(resolved.startIndex..<resolved.endIndex, in: resolved)
        let matches = regex.matches(in: resolved, range: nsRange)

        // Process matches in reverse order to preserve string indices
        for match in matches.reversed() {
            guard let nameRange = Range(match.range(at: 1), in: resolved) else { continue }
            let propertyName = String(resolved[nameRange])

            // Find the property definition by name on this entity's type
            guard let entityType = entity.entityType else {
                return .failure(.unknownProperty(propertyName))
            }

            let allDefs = entityType.allPropertyDefinitions(from: campaign)
            guard let def = allDefs.first(where: { $0.name == propertyName }) else {
                return .failure(.unknownProperty(propertyName))
            }

            guard def.propertyType == .number else {
                return .failure(.nonNumericProperty(propertyName))
            }

            let value = entity.value(for: def)?.numberValue ?? 0.0
            let fullRange = Range(match.range, in: resolved)!
            resolved.replaceSubrange(fullRange, with: String(value))
        }

        // Step 2: Parse and evaluate the arithmetic expression
        var parser = ExpressionParser(input: resolved)
        do {
            let result = try parser.parseExpression()
            // Ensure all input consumed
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

    /// A simple recursive descent parser for arithmetic expressions.
    private struct ExpressionParser {
        var input: String
        var index: String.Index

        init(input: String) {
            self.input = input
            self.index = input.startIndex
        }

        var isAtEnd: Bool { index >= input.endIndex }

        var currentChar: Character? {
            isAtEnd ? nil : input[index]
        }

        mutating func advance() {
            if !isAtEnd { index = input.index(after: index) }
        }

        mutating func skipWhitespace() {
            while let c = currentChar, c.isWhitespace { advance() }
        }

        /// expression = term (('+' | '-') term)*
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

        /// term = unary (('*' | '/') unary)*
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

        /// unary = ('-' | '+')? primary
        mutating func parseUnary() throws -> Double {
            skipWhitespace()
            if let c = currentChar {
                if c == "-" {
                    advance()
                    return -(try parsePrimary())
                } else if c == "+" {
                    advance()
                    return try parsePrimary()
                }
            }
            return try parsePrimary()
        }

        /// primary = number | functionCall | '(' expression ')'
        mutating func parsePrimary() throws -> Double {
            skipWhitespace()
            guard let c = currentChar else {
                throw EvalError.syntaxError("Unexpected end of expression")
            }

            // Parenthesized expression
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

            // Number literal
            if c.isNumber || c == "." {
                return try parseNumber()
            }

            // Function call: name(args)
            if c.isLetter {
                return try parseFunctionCall()
            }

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

            // Parse arguments (comma-separated)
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
            switch name {
            case "floor":
                guard args.count == 1 else { throw EvalError.syntaxError("floor() takes 1 argument") }
                return Foundation.floor(args[0])
            case "ceil":
                guard args.count == 1 else { throw EvalError.syntaxError("ceil() takes 1 argument") }
                return Foundation.ceil(args[0])
            case "round":
                guard args.count == 1 else { throw EvalError.syntaxError("round() takes 1 argument") }
                return Foundation.round(args[0])
            case "abs":
                guard args.count == 1 else { throw EvalError.syntaxError("abs() takes 1 argument") }
                return Swift.abs(args[0])
            case "min":
                guard args.count == 2 else { throw EvalError.syntaxError("min() takes 2 arguments") }
                return Swift.min(args[0], args[1])
            case "max":
                guard args.count == 2 else { throw EvalError.syntaxError("max() takes 2 arguments") }
                return Swift.max(args[0], args[1])
            default:
                throw EvalError.unknownFunction(name)
            }
        }
    }

    // MARK: - Display Helpers

    /// Format a computed result for display.
    static func displayString(
        formula: String,
        entity: EntityInstance,
        campaign: Campaign?
    ) -> String {
        switch evaluate(formula: formula, entity: entity, campaign: campaign) {
        case .success(let value):
            // Show as integer if whole number, otherwise 1 decimal place
            if value == Foundation.floor(value) {
                return String(Int(value))
            } else {
                return String(format: "%.1f", value)
            }
        case .failure(let error):
            return "⚠ \(error.localizedDescription)"
        }
    }
}