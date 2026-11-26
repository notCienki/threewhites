import Foundation
import SwiftData
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct TechniqueInsightsTests {
    init() {
        useSourceCopy()
    }

    /// Three earlier sets at 120 kg: sticking 12 cm above the bottom, 5 cm sideways, first rep 0.41 m/s.
    private func history(_ context: ModelContext, count: Int = 3) -> [LiftSet] {
        (0..<count).map { index in
            insertSet(context, at: monday - Double(index + 1) * day, weight: 120, reps: 3,
                      velocities: [0.41, 0.36, 0.3], sticking: 0.12, drift: 0.05)
        }
    }

    @Test func noInsightsWithShortHistory() throws {
        let context = try inMemoryContext()
        let past = history(context, count: 2)
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.55, 0.5, 0.45], sticking: 0.2, drift: 0.12)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]).isEmpty)
    }

    @Test func higherStickingPointIsReported() throws {
        let context = try inMemoryContext()
        let past = history(context)
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.41, 0.36, 0.3], sticking: 0.16, drift: 0.05)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]) == ["Zacięcie wyżej niż zwykle: 16 cm nad dołem (zwykle 12 cm)."])
    }

    @Test func similarSetGivesNoSentence() throws {
        let context = try inMemoryContext()
        let past = history(context)
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.42, 0.36, 0.3], sticking: 0.13, drift: 0.06)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]).isEmpty)
    }

    @Test func moreSidewaysTravelIsReported() throws {
        let context = try inMemoryContext()
        let past = history(context)
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.41, 0.36, 0.3], sticking: 0.12, drift: 0.09)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]) == ["Gryf jechał w poziomie więcej niż zwykle: 9 cm (zwykle 5 cm)."])
    }

    @Test func fasterAtTheSameWeightIsReported() throws {
        let context = try inMemoryContext()
        let past = history(context)
        let set = insertSet(context, weight: 122.5, reps: 3, velocities: [0.48, 0.4, 0.33], sticking: 0.12, drift: 0.05)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]) == ["Szybciej niż zwykle przy tym ciężarze: 0,48 m/s (zwykle 0,41 m/s)."])
    }

    @Test func velocityIsComparedOnlyAtSimilarWeight() throws {
        let context = try inMemoryContext()
        let past = history(context)
        let set = insertSet(context, weight: 100, reps: 3, velocities: [0.6, 0.55, 0.5], sticking: 0.12, drift: 0.05)
        #expect(TechniqueInsights.sentences(for: set, history: past + [set]).isEmpty)
    }

    @Test func scatteredPathIsReported() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3, spread: 0.024)
        #expect(TechniqueInsights.sentences(for: set, history: [set]) == ["Tor gryfu rozjeżdżał się między powtórzeniami (rozrzut 2 cm)."])
    }

    @Test func twoSimilarSetsAreNotEnoughForSpeed() throws {
        let context = try inMemoryContext()
        let past = [insertSet(context, at: monday - day, weight: 120, reps: 3, velocities: [0.41, 0.36, 0.3]),
                    insertSet(context, at: monday - 2 * day, weight: 120, reps: 3, velocities: [0.43, 0.36, 0.3]),
                    insertSet(context, at: monday - 3 * day, weight: 150, reps: 3, velocities: [0.3, 0.25, 0.2])]
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.5, 0.45, 0.4])
        #expect(!TechniqueInsights.sentences(for: set, history: past + [set]).contains { $0.contains("niż zwykle przy tym ciężarze") })
    }

    @Test func medianOfAnEvenCountAveragesTheMiddlePair() {
        #expect(Statistics.median([0.40, 0.50]) == 0.45)
        #expect(Statistics.median([3, 1, 2]) == 2)
        #expect(Statistics.median([]) == 0)
    }
}
