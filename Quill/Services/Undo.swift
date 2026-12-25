import Foundation
import SwiftData
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension ModelContext {
    /// Makes a change as one named undo step, and saves it. Autosave can wait
    /// long enough for iCloud to refresh a record and lose an unsaved edit.
    func performUndoable<T>(_ actionName: String, _ body: () throws -> T) rethrows -> T {
        undoManager?.beginUndoGrouping()
        defer {
            // Named last, so that a change made of smaller ones keeps its own
            // name in the Undo menu.
            undoManager?.setActionName(actionName)
            undoManager?.endUndoGrouping()
            saveChanges()
        }
        return try body()
    }

    /// Runs a change that undo must never reverse.
    func performWithoutUndo<T>(_ body: () throws -> T) rethrows -> T {
        // SwiftData tells the undo manager later, so what came before must
        // reach it now, and what the body does must not reach it at all.
        processPendingChanges()
        let saved = undoManager
        undoManager = nil
        defer {
            processPendingChanges()
            undoManager = saved
        }
        return try body()
    }

    /// Makes a change that deletes something. SwiftData can't bring back what
    /// it has deleted, and crashes if an older undo step touches it, so the
    /// undo history starts again from here.
    func performForGood(_ body: () -> Void) {
        undoManager?.removeAllActions()
        performWithoutUndo {
            body()
            saveChanges()
        }
    }

    /// Saves, and tells the GM if that fails.
    func saveChanges() {
        guard hasChanges else { return }
        do {
            try save()
        } catch {
            NotificationCenter.default.post(name: .saveFailed, object: nil)
        }
    }
}

extension Notification.Name {
    /// A change is on screen but not stored.
    static let saveFailed = Notification.Name("QuillSaveFailed")
}

/// What can be undone and redone now. An undo manager doesn't tell SwiftUI
/// when it changes, so the menus and the Undo button follow this instead. It
/// lives as long as the app.
@Observable
final class UndoHistory {
    /// "Undo Move Track", or nil with nothing to undo.
    private(set) var undoTitle: String?
    private(set) var redoTitle: String?

    @ObservationIgnored private let context: ModelContext
    /// How many steps Redo can repeat. Undoing an addition deletes what was
    /// added, and SwiftData can't bring that back.
    @ObservationIgnored private var redoableSteps = 0

    init(context: ModelContext) {
        self.context = context
        let changes: [Notification.Name] = [.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange,
                                            .NSUndoManagerDidRedoChange, ModelContext.didSave]
        for name in changes {
            // From any undo manager, because a text field has one of its own.
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
        }
        for name in Self.typingEnds {
            // The field still has the keyboard at this point, so look once it has gone.
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in self?.update() }
            }
        }
    }

    #if os(macOS)
    private static let typingEnds = [NSText.didEndEditingNotification, NSControl.textDidEndEditingNotification]
    #else
    private static let typingEnds = [UITextField.textDidEndEditingNotification, UITextView.textDidEndEditingNotification]
    #endif

    func undo() {
        if let typing, typing.canUndo { return typing.undo() }
        context.undoManager?.undo()
        redoableSteps = context.deletedModelsArray.isEmpty ? redoableSteps + 1 : 0
        // Saved at once, so that undoing a share takes it off open pages.
        context.saveChanges()
        update()
    }

    func redo() {
        if let typing, typing.canRedo { return typing.redo() }
        guard redoableSteps > 0 else { return }
        context.undoManager?.redo()
        redoableSteps -= 1
        context.saveChanges()
        update()
    }

    private func update() {
        func undoTitle(_ manager: UndoManager?) -> String? { manager?.canUndo == true ? manager?.undoMenuItemTitle : nil }
        func redoTitle(_ manager: UndoManager?) -> String? { manager?.canRedo == true ? manager?.redoMenuItemTitle : nil }
        // A new change empties the redo list.
        if context.undoManager?.canRedo != true { redoableSteps = 0 }
        let undo = undoTitle(typing) ?? undoTitle(context.undoManager)
        let redo = redoTitle(typing) ?? (redoableSteps > 0 ? redoTitle(context.undoManager) : nil)
        if self.undoTitle != undo { self.undoTitle = undo }
        if self.redoTitle != redo { self.redoTitle = redo }
    }

    /// The history of the text being typed, which goes first.
    private var typing: UndoManager? {
        #if os(macOS)
        (NSApp.keyWindow?.firstResponder as? NSTextView)?.undoManager
        #else
        UIResponder.current is any UITextInput ? UIResponder.current?.undoManager : nil
        #endif
    }
}

#if os(iOS)
private extension UIResponder {
    private static weak var found: UIResponder?

    /// What the keyboard types into. UIKit only tells by sending it a message.
    static var current: UIResponder? {
        found = nil
        UIApplication.shared.sendAction(#selector(noteCurrent), to: nil, from: nil, for: nil)
        return found
    }

    @objc func noteCurrent() { Self.found = self }
}
#endif
