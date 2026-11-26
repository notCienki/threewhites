import Foundation
import SwiftData
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct HistoryStoreTests {
    @Test func savedSetsGroupByDayNewestFirst() throws {
        let context = try inMemoryContext()
        let older = insertSet(context, at: monday, weight: 100)
        let morning = insertSet(context, at: monday + day, weight: 110)
        let evening = insertSet(context, at: monday + day + 3600, weight: 120)
        let days = try HistoryStore(context: context).days(calendar: utc)
        #expect(days.map { $0.sets.map(\.id) } == [[evening.id, morning.id], [older.id]])
    }

    @Test func draftsStayOutOfHistory() throws {
        let context = try inMemoryContext()
        insertSet(context)
        let store = HistoryStore(context: context)
        #expect(try store.days(calendar: utc).isEmpty)
        #expect(try store.latestByLift().isEmpty)
        #expect(try store.drafts().count == 1)
    }

    @Test func savingTurnsADraftIntoHistory() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        let store = HistoryStore(context: context)
        try store.save(draft, weightKg: 122.5, reps: 2)
        #expect(draft.status == .saved)
        #expect(draft.weightKg == 122.5)
        #expect(draft.reps == 2)
        #expect(draft.detectedReps == 3)
        #expect(try store.drafts().isEmpty)
    }

    @Test func latestByLiftPicksTheNewestSavedSet() throws {
        let context = try inMemoryContext()
        insertSet(context, lift: .bench, at: monday, weight: 100)
        let newest = insertSet(context, lift: .bench, at: monday + day, weight: 105)
        let squat = insertSet(context, lift: .squat, at: monday, weight: 180)
        let latest = try HistoryStore(context: context).latestByLift()
        #expect(latest[.bench]?.id == newest.id)
        #expect(latest[.squat]?.id == squat.id)
        #expect(latest[.deadlift] == nil)
    }

    @Test func suggestedWeightComesFromTheLastSetOfThatLift() throws {
        let context = try inMemoryContext()
        insertSet(context, lift: .squat, at: monday, weight: 180)
        insertSet(context, lift: .bench, at: monday + day, weight: 120)
        let store = HistoryStore(context: context)
        #expect(try store.suggestedWeight(for: .squat) == 180)
        #expect(try store.suggestedWeight(for: .deadlift) == nil)
    }

    @Test func discardRemovesTheDraft() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        let store = HistoryStore(context: context)
        try store.discard(draft)
        #expect(try context.fetch(FetchDescriptor<LiftSet>()).isEmpty)
    }

    @Test func updateChangesWeightAndReps() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 100, reps: 3)
        try HistoryStore(context: context).update(set, weightKg: 102.5, reps: 4)
        #expect(set.weightKg == 102.5)
        #expect(set.reps == 4)
    }

    @Test func deleteCallsBackWithTheVideo() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 100, video: .local(fileName: "a.mov"))
        var deleted: [VideoReference] = []
        try HistoryStore(context: context, onDelete: { deleted.append($0) }).delete(set)
        #expect(deleted == [.local(fileName: "a.mov")])
        #expect(try context.fetch(FetchDescriptor<LiftSet>()).isEmpty)
    }

    @Test func deletingASetKeepsTheVideoOfItsSibling() throws {
        let context = try inMemoryContext()
        let shared = VideoReference.local(fileName: "two-sets.mov")
        let first = insertSet(context, weight: 100, video: shared)
        insertSet(context, at: monday + 30, weight: 100, video: shared)
        var released: [VideoReference] = []
        try HistoryStore(context: context, onDelete: { released.append($0) }).delete(first)
        #expect(released.isEmpty)
    }

    @Test func deletingTheLastSetReleasesTheVideo() throws {
        let context = try inMemoryContext()
        let shared = VideoReference.local(fileName: "two-sets.mov")
        let first = insertSet(context, weight: 100, video: shared)
        let second = insertSet(context, at: monday + 30, weight: 100, video: shared)
        var released: [VideoReference] = []
        let store = HistoryStore(context: context, onDelete: { released.append($0) })
        try store.delete(first)
        try store.delete(second)
        #expect(released == [shared])
    }

    @Test func discardingTheOnlyDraftReleasesItsVideo() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context, video: .local(fileName: "d.mov"))
        var released: [VideoReference] = []
        try HistoryStore(context: context, onDelete: { released.append($0) }).discard(draft)
        #expect(released == [.local(fileName: "d.mov")])
    }

    @Test func sharedGalleryCopyIsSettledOnceForAllItsSets() async throws {
        let context = try inMemoryContext()
        let shared = VideoReference.galleryPendingLocal(fileName: "s.mov")
        let a = insertSet(context, weight: 100, video: shared)
        let b = insertSet(context, at: monday + 30, weight: 100, video: shared)
        var calls = 0
        await HistoryStore(context: context).settleGalleryCopies { reference in
            calls += 1
            return reference == shared ? .gallery(assetID: "G") : reference
        }
        #expect(calls == 1)
        #expect(a.video == .gallery(assetID: "G"))
        #expect(b.video == .gallery(assetID: "G"))
    }

    @Test func savingKeepsRpeAndNote() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        let store = HistoryStore(context: context)
        try store.save(draft, weightKg: 140, reps: 3, rpe: 8.5, note: "  łokcie uciekały ")
        #expect(draft.rpe == 8.5)
        #expect(draft.note == "łokcie uciekały")
        try store.update(draft, weightKg: 140, reps: 3, rpe: nil, note: "   ")
        #expect(draft.rpe == nil)
        #expect(draft.note == nil)
    }

    @Test func rpeOutsideTheScaleIsDropped() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        try HistoryStore(context: context).save(draft, weightKg: 140, reps: 3, rpe: 11, note: nil)
        #expect(draft.rpe == nil)
    }

    @Test func removingARepRecomputesTheSet() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        try HistoryStore(context: context).removeRep(at: 1, from: set)
        let analysis = try #require(set.analysis)
        #expect(analysis.set.reps.map(\.metrics.meanVelocity) == [0.45, 0.33])
        #expect(abs(analysis.set.metrics.velocityLossPercent - (0.45 - 0.33) / 0.45 * 100) < 1e-9)
        #expect(set.reps == 2)
        #expect(set.detectedReps == 2)
    }

    @Test func theOnlyRepCannotBeRemoved() throws {
        let context = try inMemoryContext()
        let set = LiftSet(date: monday, lift: .bench, mode: .training, video: .local(fileName: "a.mov"),
                          analysis: sampleStored(sampleSet(velocities: [0.4])), setIndex: 0, setCount: 1)
        context.insert(set)
        #expect(throws: HistoryStore.EditError.lastRep) { try HistoryStore(context: context).removeRep(at: 0, from: set) }
    }

    @Test func removedRepStaysRemovedAfterFetchingAgain() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3)
        try HistoryStore(context: context).removeRep(at: 0, from: set)
        let fetched = try #require(try context.fetch(FetchDescriptor<LiftSet>()).first)
        #expect(fetched.analysis?.set.reps.count == 2)
    }
}
