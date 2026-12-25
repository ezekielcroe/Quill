import SwiftData
import SwiftUI

/// The months in Settings, in the order of the year. A month moves when its
/// handle is dragged.
struct MonthRows: View {
    let calendar: CalendarSystem

    @Environment(\.modelContext) private var modelContext
    /// The middle of each row on screen, to tell where a drag has got to.
    @State private var middles: [UUID: CGFloat] = [:]
    /// Goes back to nil by itself, even if the system stops the drag.
    @GestureState private var drag: Drag?

    private struct Drag {
        let month: CalendarMonth
        let height: CGFloat
    }

    struct Drop: Equatable {
        let place: Int
        /// From the middle of the row in that place to the line that shows
        /// where the month will go.
        let lineOffset: CGFloat
    }

    var body: some View {
        let months = calendar.months
        let target = drag.flatMap { drop(of: $0.month, at: $0.height) }
        ForEach(Array(months.enumerated()), id: \.element.id) { index, month in
            HStack {
                handle(for: month, at: index, isLast: index == months.count - 1)
                NameField(name: month.name, kind: "Month") { name in edit(month) { $0.name = name } }
                    .labelsHidden()
                Stepper("\(month.dayCount) days", value: dayCount(of: month), in: 1...100).fixedSize()
                RemoveButton(name: month.name) {
                    modelContext.performUndoable("Remove Month") { calendar.removeMonth(month) }
                }
            }
            .opacity(drag?.month.id == month.id ? 0.4 : 1)
            .overlay {
                if let target, target.place == index {
                    Capsule().fill(Color.accent).frame(height: 3).offset(y: target.lineOffset)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: { middles[month.id] = $0 }
            .sensoryFeedback(.selection, trigger: target?.place == index) { $1 }
        }
    }

    private func handle(for month: CalendarMonth, at index: Int, isLast: Bool) -> some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .rowTapTarget()
            .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
                .updating($drag) { value, drag, _ in drag = Drag(month: month, height: value.location.y) }
                .onEnded { value in
                    if let target = drop(of: month, at: value.location.y) { move(month, to: target.place) }
                })
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .help("Drag to move \(month.name)")
            .accessibilityLabel("Move \(month.name)")
            .accessibilityActions {
                if index > 0 { Button("Move Up") { move(month, to: index - 1) } }
                if !isLast { Button("Move Down") { move(month, to: index + 1) } }
            }
    }

    private func drop(of month: CalendarMonth, at height: CGFloat) -> Drop? {
        Self.drop(of: month.id, at: height, in: calendar.months.map(\.id), middles: middles)
    }

    /// Where a row goes when it is let go at some height. Nil if it is there
    /// already.
    static func drop(of row: UUID, at height: CGFloat, in order: [UUID], middles: [UUID: CGFloat]) -> Drop? {
        // A row that has not been on screen yet is further down.
        let place = order.filter { $0 != row && middles[$0, default: .infinity] < height }.count
        guard let start = order.firstIndex(of: row), place != start else { return nil }
        // Rows are equally tall, so the line on the far side of this one is
        // half as far away as the row on its near side.
        let nearer = order[place > start ? place - 1 : place + 1]
        return Drop(place: place, lineOffset: ((middles[order[place]] ?? 0) - (middles[nearer] ?? 0)) / 2)
    }

    private func move(_ month: CalendarMonth, to place: Int) {
        modelContext.performUndoable("Move Month") { calendar.moveMonth(month, to: place) }
    }

    private func edit(_ month: CalendarMonth, _ body: (inout CalendarMonth) -> Void) {
        if let index = calendar.months.firstIndex(where: { $0.id == month.id }) { body(&calendar.months[index]) }
    }

    private func dayCount(of month: CalendarMonth) -> Binding<Int> {
        Binding(get: { month.dayCount }, set: { days in
            modelContext.performUndoable("Change Month") { edit(month) { $0.dayCount = days } }
        })
    }
}
