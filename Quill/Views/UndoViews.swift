import SwiftUI

/// Undo and Redo in the menu bar, and ⌘Z on a keyboard.
struct UndoCommands: Commands {
    let history: UndoHistory

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) { UndoMenuItems(history: history) }
    }
}

/// A view of its own, because commands don't follow changes in a model.
private struct UndoMenuItems: View {
    let history: UndoHistory

    var body: some View {
        Button(history.undoTitle ?? "Undo", action: history.undo)
            .keyboardShortcut("z")
            .disabled(history.undoTitle == nil)
        Button(history.redoTitle ?? "Redo", action: history.redo)
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(history.redoTitle == nil)
    }
}

#if os(iOS)
extension View {
    /// Undo in the toolbar, for hands without a keyboard. Holding it down
    /// says what it would undo, and offers Redo.
    func undoButton() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) { UndoButton() }
        }
    }
}

private struct UndoButton: View {
    @Environment(UndoHistory.self) private var history

    var body: some View {
        Menu {
            Button(history.undoTitle ?? "Undo", systemImage: "arrow.uturn.backward", action: history.undo)
                .disabled(history.undoTitle == nil)
            Button(history.redoTitle ?? "Redo", systemImage: "arrow.uturn.forward", action: history.redo)
                .disabled(history.redoTitle == nil)
        } label: {
            Label(history.undoTitle ?? "Undo", systemImage: "arrow.uturn.backward")
        } primaryAction: {
            if history.undoTitle != nil { history.undo() }
        }
        .disabled(history.undoTitle == nil && history.redoTitle == nil)
    }
}
#endif
