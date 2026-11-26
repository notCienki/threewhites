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
}
