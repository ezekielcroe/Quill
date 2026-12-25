import Foundation
import SwiftData

extension ModelContext {
    /// Wrap a user-initiated mutation in a named undo group so ⌘Z and the
    /// Edit menu read correctly ("Undo Advance Date", "Undo Delete Event").
    func performUndoable<T>(_ actionName: String, _ body: () throws -> T) rethrows -> T {
        undoManager?.beginUndoGrouping()
        undoManager?.setActionName(actionName)
        defer {
            undoManager?.endUndoGrouping()
            // Persist each named action immediately. Autosave batches lazily,
            // and a CloudKit mirroring reset can refresh objects from disk in
            // between — an unsaved edit would silently vanish.
            if hasChanges { try? save() }
        }
        return try body()
    }

    /// Runs a change that undo must never reverse.
    func performWithoutUndo<T>(_ body: () throws -> T) rethrows -> T {
        let saved = undoManager
        undoManager = nil
        defer { undoManager = saved }
        return try body()
    }
}
