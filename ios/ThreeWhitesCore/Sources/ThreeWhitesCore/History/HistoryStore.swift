import Foundation
import SwiftData
import ThreeWhitesKit

public struct DaySection: Identifiable {
    public let day: Date
    public let sets: [LiftSet]
    public var id: Date { day }
}

/// Saved sets (history, „Ostatnio”, weight hints) and the drafts waiting to be saved.
@MainActor
public final class HistoryStore {
    private let context: ModelContext
    private let onDelete: (VideoReference) -> Void

    public init(context: ModelContext, onDelete: @escaping (VideoReference) -> Void = { _ in }) {
        self.context = context
        self.onDelete = onDelete
    }

    public func save(_ set: LiftSet, weightKg: Double, reps: Int) throws {
        set.weightKg = weightKg
        set.reps = reps
        set.status = .saved
        try context.save()
    }

    public func discard(_ set: LiftSet) throws {
        context.delete(set)
        try context.save()
    }

    public func update(_ set: LiftSet, weightKg: Double, reps: Int) throws {
        set.weightKg = weightKg
        set.reps = reps
        try context.save()
    }

    public func delete(_ set: LiftSet) throws {
        onDelete(set.video)
        context.delete(set)
        try context.save()
    }

    public func days(calendar: Calendar = .current) throws -> [DaySection] {
        let saved = try savedSets()
        let groups = Dictionary(grouping: saved) { calendar.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { DaySection(day: $0, sets: groups[$0] ?? []) }
    }

    public func latestByLift() throws -> [Lift: LiftSet] {
        var latest: [Lift: LiftSet] = [:]
        for set in try savedSets() where latest[set.lift] == nil { latest[set.lift] = set }
        return latest
    }

    public func drafts() throws -> [LiftSet] {
        let draft = SetStatus.draft.rawValue
        return try context.fetch(FetchDescriptor<LiftSet>(predicate: #Predicate { $0.statusRaw == draft },
                                                          sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }

    public func suggestedWeight(for lift: Lift) throws -> Double? {
        try latestByLift()[lift]?.weightKg
    }

    /// Saved sets, newest first.
    public func savedSets() throws -> [LiftSet] {
        let saved = SetStatus.saved.rawValue
        return try context.fetch(FetchDescriptor<LiftSet>(predicate: #Predicate { $0.statusRaw == saved },
                                                          sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }
}
