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
    private var isSettling = false

    public init(context: ModelContext, onDelete: @escaping (VideoReference) -> Void = { _ in }) {
        self.context = context
        self.onDelete = onDelete
    }

    public static let rpeScale = 6.0...10.0

    public enum EditError: Error, Equatable {
        case lastRep, damagedAnalysis
    }

    /// Drops a movement the engine took for a rep; the set's speed and velocity loss are worked out again.
    public func removeRep(at index: Int, from set: LiftSet) throws {
        guard let stored = set.analysis else { throw EditError.damagedAnalysis }
        guard stored.set.reps.count > 1 else { throw EditError.lastRep }
        guard stored.set.reps.indices.contains(index) else { return }
        var reps = stored.set.reps
        reps.remove(at: index)
        let analysis = SetAnalysis(reps: reps,
                                   metrics: SetMetrics(reps: reps.map(\.metrics), pathSpreadMeters: stored.set.metrics.pathSpreadMeters),
                                   timeRange: stored.set.timeRange, barPath: stored.set.barPath)
        set.replaceAnalysis(StoredSetAnalysis(set: analysis, fps: stored.fps, frameSize: stored.frameSize, notes: stored.notes,
                                              trackingConfidence: stored.trackingConfidence, scaleAdjusted: stored.scaleAdjusted))
        set.detectedReps = reps.count
        set.reps = max(1, set.reps - 1)
        try context.save()
    }

    public func save(_ set: LiftSet, weightKg: Double, reps: Int, rpe: Double? = nil, note: String? = nil) throws {
        apply(to: set, weightKg: weightKg, reps: reps, rpe: rpe, note: note)
        set.status = .saved
        try context.save()
    }

    public func discard(_ set: LiftSet) throws {
        let video = set.video
        context.delete(set)
        try context.save()
        release(video)
    }

    public func update(_ set: LiftSet, weightKg: Double, reps: Int, rpe: Double? = nil, note: String? = nil) throws {
        apply(to: set, weightKg: weightKg, reps: reps, rpe: rpe, note: note)
        try context.save()
    }

    /// RPE only on the 6–10 scale in half steps; a blank note is no note.
    private func apply(to set: LiftSet, weightKg: Double, reps: Int, rpe: Double?, note: String?) {
        set.weightKg = weightKg
        set.reps = reps
        set.rpe = rpe.flatMap { Self.rpeScale.contains($0) && ($0 * 2).rounded() == $0 * 2 ? $0 : nil }
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        set.note = trimmed?.isEmpty == false ? trimmed : nil
    }

    public func delete(_ set: LiftSet) throws {
        let video = set.video
        context.delete(set)
        try context.save()
        release(video)
    }

    /// Lets go of a recording once no set or pending analysis refers to it any more (sets of one video share it).
    public func release(_ video: VideoReference) {
        guard references(to: video) == 0 else { return }
        onDelete(video)
    }

    private func references(to video: VideoReference) -> Int {
        let (kind, value) = video.storage
        let sets = (try? context.fetchCount(FetchDescriptor<LiftSet>(
            predicate: #Predicate { $0.videoKind == kind && $0.videoValue == value }))) ?? 0
        let pending = (try? context.fetchCount(FetchDescriptor<PendingRecording>(
            predicate: #Predicate { $0.videoKind == kind && $0.videoValue == value }))) ?? 0
        return sets + pending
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

    /// Retries gallery copies that failed before, once per file, updating every set and pending analysis that
    /// shares it. Runs one at a time: overlapping calls would save the same file twice.
    public func settleGalleryCopies(_ settle: (VideoReference) async -> VideoReference) async {
        guard !isSettling else { return }
        isSettling = true
        defer { isSettling = false }
        let kind = VideoReference.galleryPendingLocal(fileName: "").storage.kind
        let sets = (try? context.fetch(FetchDescriptor<LiftSet>(predicate: #Predicate { $0.videoKind == kind }))) ?? []
        let pending = (try? context.fetch(FetchDescriptor<PendingRecording>(predicate: #Predicate { $0.videoKind == kind }))) ?? []
        var settled: [VideoReference: VideoReference] = [:]
        for reference in sets.map(\.video) + pending.map(\.video) where settled[reference] == nil {
            settled[reference] = await settle(reference)
        }
        for set in sets { set.video = settled[set.video] ?? set.video }
        for recording in pending { recording.video = settled[recording.video] ?? recording.video }
        try? context.save()
    }

    /// Saved sets, newest first.
    public func savedSets() throws -> [LiftSet] {
        let saved = SetStatus.saved.rawValue
        return try context.fetch(FetchDescriptor<LiftSet>(predicate: #Predicate { $0.statusRaw == saved },
                                                          sortBy: [SortDescriptor(\.date, order: .reverse)]))
    }
}
