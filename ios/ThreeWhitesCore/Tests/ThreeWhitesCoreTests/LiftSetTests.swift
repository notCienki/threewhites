import Foundation
import SwiftData
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct LiftSetTests {
    private func newSet(lift: Lift = .bench, mode: AnalysisMode = .ipf) -> LiftSet {
        LiftSet(date: Date(timeIntervalSince1970: 1_790_000_000), lift: lift, mode: mode,
                video: .gallery(assetID: "A1"), analysis: sampleStored(), setIndex: 0, setCount: 1)
    }

    @Test func newSetIsADraftWithDetectedReps() {
        let set = newSet()
        #expect(set.status == .draft)
        #expect(set.reps == 3)
        #expect(set.detectedReps == 3)
        #expect(set.weightKg == nil)
    }

    @Test func analysisSurvivesSaveAndFetch() throws {
        let context = try inMemoryContext()
        context.insert(newSet())
        try context.save()
        let fetched = try #require(try context.fetch(FetchDescriptor<LiftSet>()).first)
        #expect(fetched.analysis == sampleStored())
        #expect(fetched.video == .gallery(assetID: "A1"))
    }

    @Test func liftAndModeRoundTrip() {
        let set = newSet(lift: .deadlift, mode: .training)
        #expect(set.lift == .deadlift)
        #expect(set.mode == .training)
    }

    @Test func videoReferenceKindsRoundTrip() {
        let set = newSet()
        for reference in [VideoReference.gallery(assetID: "X"), .local(fileName: "a.mov"), .galleryPendingLocal(fileName: "b.mov")] {
            set.video = reference
            #expect(set.video == reference)
        }
    }

    @Test func storedSetsSplitAResultPerSet() {
        let stored = StoredSetAnalysis.sets(from: sampleResult(sets: [sampleSet(), sampleSet(velocities: [0.3])],
                                                               notes: [.scaleAdjusted]))
        #expect(stored.count == 2)
        #expect(stored.allSatisfy { $0.fps == 60 && $0.notes == [.scaleAdjusted] })
        #expect(stored[1].set.reps.count == 1)
    }
}
