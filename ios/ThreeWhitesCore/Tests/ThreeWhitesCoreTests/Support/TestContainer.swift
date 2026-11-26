import SwiftData
@testable import ThreeWhitesCore

@MainActor
func inMemoryContext() throws -> ModelContext {
    let container = try ModelContainer(for: Schema(CoreSchema.models),
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    return ModelContext(container)
}
