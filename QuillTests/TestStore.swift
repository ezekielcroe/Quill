import SwiftData
@testable import Quill

/// In-memory stores for tests. A `ModelContext` doesn't keep its container
/// alive, and touching a model after its container is released crashes the
/// whole run, so containers are held here until the process ends.
@MainActor
enum TestStore {
    private static var containers: [ModelContainer] = []

    static func context() throws -> ModelContext {
        let container = try QuillContainer.makeInMemory()
        containers.append(container)
        return container.mainContext
    }
}
