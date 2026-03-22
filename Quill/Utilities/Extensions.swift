import SwiftUI

// MARK: - Color from Hex

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)

        let r, g, b: Double
        switch hex.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        case 8:
            r = Double((int >> 24) & 0xFF) / 255.0
            g = Double((int >> 16) & 0xFF) / 255.0
            b = Double((int >> 8) & 0xFF) / 255.0
        default:
            r = 0; g = 0; b = 0
        }

        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - Date Formatting Helpers

extension CalendarDate {
    func displayString(in calendarSystem: CalendarSystem?) -> String {
        guard let cal = calendarSystem else {
            return "Day \(day), Month \(monthIndex + 1), Year \(year)"
        }
        let months = cal.months.sorted { $0.sortOrder < $1.sortOrder }
        let monthName = months[safe: monthIndex]?.name ?? "Month \(monthIndex + 1)"
        return "Day \(day) of \(monthName), Year \(year) \(cal.epochName)"
    }
}

// MARK: - SidebarDestination Identifiable

extension SidebarDestination: Identifiable {
    var id: String {
        switch self {
        case .entityType(let uuid): return "entityType-\(uuid.uuidString)"
        case .schema: return "schema"
        case .calendar: return "calendar"
        case .clocks: return "clocks"
        case .mechanics: return "mechanics"
        case .search: return "search"
        case .sharing: return "sharing"
        case .export: return "export"
        case .settings: return "settings"
        case .help: return "help"
        }
    }
}

// MARK: - Adaptive Layout Helpers

extension View {
    /// Apply different modifiers based on horizontal size class.
    @ViewBuilder
    func adaptiveHorizontalPadding() -> some View {
        self.padding(.horizontal, QuillTheme.pageInset)
    }

    /// Consistent sheet presentation for iOS with detents.
    @ViewBuilder
    func quillSheet() -> some View {
        #if os(iOS)
        self.presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        #else
        self
        #endif
    }
}
