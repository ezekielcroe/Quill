import Foundation

/// Where to cut a long text into separate notes.
enum NoteSplit: CaseIterable, Identifiable {
    case headings, blankLines, lines

    var id: Self { self }

    /// The separate texts, without the marks that divided them.
    func pieces(of text: String) -> [String] {
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
        var pieces: [[String]] = [[]]
        for line in lines {
            switch self {
            case .headings:
                if let heading = line.prefixMatch(of: /\s*#{1,6}\s+/) {
                    pieces.append([String(line[heading.range.upperBound...])])
                } else {
                    pieces[pieces.count - 1].append(line)
                }
            case .blankLines:
                if line.allSatisfy(\.isWhitespace) { pieces.append([]) } else { pieces[pieces.count - 1].append(line) }
            case .lines:
                pieces.append([line.replacing(/^\s*[-*•–]\s+/, with: "")])
            }
        }
        return pieces
            .map { $0.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// The best cut for something that looks like several notes, or nil if
    /// it reads as one.
    static func suggested(for text: String) -> NoteSplit? {
        if text.matches(of: /(?m)^\s*#{1,6}\s+\S/).count >= 2 { return .headings }
        let blocks = NoteSplit.blankLines.pieces(of: text).count
        if blocks >= 3 { return .blankLines }
        return blocks == 1 && NoteSplit.lines.pieces(of: text).count >= 4 ? .lines : nil
    }
}
