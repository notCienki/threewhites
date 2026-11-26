import Foundation
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct ProgressStatsTests {
    @Test func epleyMatchesTheFormula() {
        #expect(abs((ProgressStats.estimatedOneRepMax(weightKg: 100, reps: 5) ?? 0) - 116.67) < 0.01)
        #expect(ProgressStats.estimatedOneRepMax(weightKg: 120, reps: 1) == 120)
        #expect(ProgressStats.estimatedOneRepMax(weightKg: 100, reps: 11) == nil)
        #expect(ProgressStats.estimatedOneRepMax(weightKg: 100, reps: 0) == nil)
    }

    @Test func bestByRepsKeepsTheHeaviest() throws {
        let context = try inMemoryContext()
        let sets = [insertSet(context, weight: 100, reps: 3), insertSet(context, at: monday + day, weight: 110, reps: 3),
                    insertSet(context, weight: 130, reps: 1), insertSet(context, lift: .squat, weight: 200, reps: 1)]
        let best = ProgressStats.bestByReps(sets, lift: .bench)
        #expect(best.map(\.reps) == [1, 3])
        #expect(best.map(\.weightKg) == [130, 110])
    }

    @Test func bestSetsIncludeSetsWithoutPlates() throws {
        let context = try inMemoryContext()
        let red = insertSet(context, mode: .ipf, weight: 140, reps: 3,
                            verdicts: [sampleVerdict(.white), sampleVerdict(.red, reason: "Pauza 0,1 s"), sampleVerdict(.white)])
        #expect(ProgressStats.bestByReps([red], lift: .bench).first?.weightKg == 140)
    }

    @Test func draftsAndMissingWeightsAreIgnored() throws {
        let context = try inMemoryContext()
        let draft = insertSet(context)
        #expect(ProgressStats.bestByReps([draft], lift: .bench).isEmpty)
        #expect(ProgressStats.oneRepMaxHistory([draft], lift: .bench, calendar: utc).isEmpty)
        #expect(ProgressStats.loadVelocity([draft], lift: .bench).isEmpty)
    }

    @Test func oneRepMaxTakesTheBestSetOfEachDay() throws {
        let context = try inMemoryContext()
        let sets = [insertSet(context, at: monday, weight: 100, reps: 5), insertSet(context, at: monday + 600, weight: 120, reps: 1),
                    insertSet(context, at: monday + day, weight: 110, reps: 3)]
        let points = ProgressStats.oneRepMaxHistory(sets, lift: .bench, calendar: utc)
        #expect(points.count == 2)
        #expect(abs(points[0].value - 120) < 0.01)
        #expect(abs(points[1].value - 121) < 0.01)
        #expect(points[0].day < points[1].day)
    }

    @Test func emptyHistoryGivesNoProgress() {
        #expect(ProgressStats.oneRepMaxHistory([], lift: .squat, calendar: utc).isEmpty)
        #expect(ProgressStats.bestByReps([], lift: .squat).isEmpty)
    }

    @Test func loadVelocityUsesTheFirstRep() throws {
        let context = try inMemoryContext()
        let set = insertSet(context, weight: 120, reps: 3, velocities: [0.42, 0.35, 0.3])
        #expect(ProgressStats.loadVelocity([set], lift: .bench) == [LoadVelocityPoint(weightKg: 120, velocity: 0.42)])
    }

    @Test func trendFitsALine() throws {
        let points = [80.0, 100, 120, 140].map { LoadVelocityPoint(weightKg: $0, velocity: 1.2 - 0.005 * $0) }
        let trend = try #require(ProgressStats.trend(points))
        #expect(abs(trend.slope + 0.005) < 1e-9)
        #expect(abs(trend.intercept - 1.2) < 1e-9)
    }

    @Test func fewPointsGiveNoTrend() {
        let points = [80.0, 100, 120].map { LoadVelocityPoint(weightKg: $0, velocity: 0.5) }
        #expect(ProgressStats.trend(points) == nil)
        #expect(ProgressStats.trend(Array(repeating: LoadVelocityPoint(weightKg: 100, velocity: 0.5), count: 5)) == nil)
    }
}
