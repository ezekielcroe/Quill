import SwiftUI

extension View {
    /// Cancel, and one button that finishes the job, for a sheet's toolbar.
    func sheetButtons(_ title: String, isDisabled: Bool, action: @escaping () -> Void) -> some View {
        cancelButton().toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(title, action: action).disabled(isDisabled)
            }
        }
    }

    func cancelButton() -> some View { modifier(CancelButton()) }

    /// The least room a sheet needs on a Mac. An iPad sizes its own sheets.
    func sheetSize(width: CGFloat, height: CGFloat) -> some View {
        #if os(macOS)
        frame(minWidth: width, minHeight: height)
        #else
        self
        #endif
    }
}

private struct CancelButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }
}

/// Where a new thing gets its name, ready to type in.
struct NewNameField: View {
    @Binding var name: String

    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Name", text: $name, prompt: Text("Required"))
            .focused($isFocused)
            .onAppear { isFocused = true }
            .fieldLabel("Name")
    }
}

/// Asks for a name, which is all most new things need.
struct NameSheet: View {
    let title: String
    let onCreate: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form { NewNameField(name: $name).onSubmit(create) }
                .formStyle(.grouped)
                .navigationTitle(title)
                .sheetButtons("Add", isDisabled: name.trimmed.isEmpty, action: create)
        }
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
        .sheetSize(width: 340, height: 160)
    }

    private func create() {
        guard !name.trimmed.isEmpty else { return }
        dismiss()
        onCreate(name.trimmed)
    }
}
