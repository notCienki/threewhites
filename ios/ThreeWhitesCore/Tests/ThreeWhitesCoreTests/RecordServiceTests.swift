import Foundation
import Testing
import ThreeWhitesDesign
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct RecordServiceTests {
    private let march = monday
    private let june = monday + 90 * day

    @Test func firstSingleIsARecord() throws {
        let context = try inMemoryContext()
        let single = insertSet(context, weight: 120, reps: 1)
        #expect(RecordService.newPlate(saving: single, among: []) != nil)
        #expect(RecordService.hasPlate(single, among: [single]))
    }

    @Test func heavierFiveDoesNotRemoveTheEarlierSingle() throws {
        let context = try inMemoryContext()
        let single = insertSet(context, at: march, weight: 120, reps: 1)
        let five = insertSet(context, at: june, weight: 120, reps: 5)
        let plates = RecordService.plates(from: [single, five])
        #expect(plates.map(\.reps).sorted() == [1, 5])
    }

    @Test func ipfSetWithARedRepIsNoRecord() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, mode: .ipf, weight: 130, reps: 3,
                            verdicts: [sampleVerdict(.white), sampleVerdict(.red, reason: "Pauza 0,12 s"), sampleVerdict(.white)])
        #expect(RecordService.newPlate(saving: set, among: []) == nil)
        #expect(RecordService.plates(from: [set]).isEmpty)
    }

    @Test func ipfSetWithNotAssessedRepStillCounts() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, mode: .ipf, weight: 130, reps: 3,
                            verdicts: [sampleVerdict(.white), sampleVerdict(.none, notAssessed: "Kamera nie z boku"), sampleVerdict(.white)])
        #expect(RecordService.newPlate(saving: set, among: []) != nil)
    }

    @Test func trainingModeCountsEnteredReps() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 140, reps: 2)
        #expect(RecordService.newPlate(saving: set, among: [])?.reps == 2)
    }

    @Test func lighterSetIsNoRecord() throws {
        let context = try inMemoryContext()
        let heavy = insertSet(context, at: march, weight: 120, reps: 1)
        let light = insertSet(context, at: june, weight: 115, reps: 1)
        #expect(RecordService.newPlate(saving: light, among: [heavy]) == nil)
        #expect(!RecordService.hasPlate(light, among: [heavy, light]))
    }

    @Test func deletingTheRecordSetRemovesItsPlate() throws {
        let context = try inMemoryContext()
        let earlier = insertSet(context, at: march, weight: 115, reps: 1)
        let record = insertSet(context, at: june, weight: 120, reps: 1)
        #expect(RecordService.plates(from: [earlier, record]).count == 2)
        #expect(RecordService.plates(from: [earlier]).map(\.weightKg) == [115])
        #expect(!RecordService.hasPlate(record, among: [earlier]))
    }

    @Test func loweringARecordSetRestoresThePreviousPlate() throws {
        let context = try inMemoryContext()
        let earlier = insertSet(context, at: march, weight: 115, reps: 1)
        let mistyped = insertSet(context, at: june, weight: 120, reps: 1)
        mistyped.weightKg = 110
        let plates = RecordService.plates(from: [earlier, mistyped])
        #expect(plates.map(\.weightKg) == [115])
        #expect(RecordService.hasPlate(earlier, among: [earlier, mistyped]))
        #expect(!RecordService.hasPlate(mistyped, among: [earlier, mistyped]))
    }

    @Test func fourRepsGiveNoPlate() throws {
        let context = try inMemoryContext()
        #expect(RecordService.newPlate(saving: insertSet(context, weight: 100, reps: 4), among: []) == nil)
    }

    @Test func draftsNeverCount() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        draft.weightKg = 200
        draft.reps = 1
        #expect(RecordService.plates(from: [draft]).isEmpty)
    }
}
