import SwiftData

public enum CoreSchema {
    public static let models: [any PersistentModel.Type] = [LiftSet.self, PendingRecording.self]
}
