import Foundation

nonisolated extension StringProtocol {
    /// Without the spaces and empty lines around it.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
