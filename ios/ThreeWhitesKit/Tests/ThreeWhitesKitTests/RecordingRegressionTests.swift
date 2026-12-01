import Foundation
import Testing
@testable import ThreeWhitesKit

/// Run with THREEWHITES_RECORDINGS=1 on a machine that has the local recordings.
@Suite(.enabled(if: Recordings.regressionRequested), .serialized) struct RecordingRegressionTests {
    private func analyze(_ url: URL, fixture: String, mode: AnalysisMode) async throws -> AnalysisResult? {
        let start = Date()
        let outcome = try await LiftAnalyzer().analyze(url, options: AnalysisOptions(lift: .bench, mode: mode),
                                                       seed: Recordings.seed(fromFixture: fixture)) { _ in }
        print("analysis of \(url.lastPathComponent) took \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
        guard case .done(let result) = outcome else { return nil }
        return result
    }

    @Test func recording6739MatchesPrototype() async throws {
        let result = try #require(try await analyze(Recordings.bench6739, fixture: "bench-6739", mode: .training))
        let reps = result.sets.flatMap(\.reps)
        #expect(reps.count == 1)
        #expect(abs((reps.first?.metrics.meanVelocity ?? 0) - 0.35) < 0.02)
        #expect(abs((reps.first?.metrics.rangeMeters ?? 0) - 0.41) < 0.01)
    }

    @Test func recording6771IsRed() async throws {
        let result = try #require(try await analyze(Recordings.bench6771, fixture: "bench-6771", mode: .ipf))
        let verdict = try #require(result.sets.first?.reps.first?.verdict)
        #expect(verdict.color == .red)
        #expect(verdict.failures.contains { $0.criterion == .benchNoDownwardPress })
    }

    @Test(arguments: [(Recordings.bench6765, "bench-6765"), (Recordings.bench6878, "bench-6878")])
    func everyRepOfALongSetIsKept(url: URL, fixture: String) async throws {
        let result = try #require(try await analyze(url, fixture: fixture, mode: .training))
        let expected = SetSegmenter.sets(reps(fixture), in: TrajectoryCleaner.signal(from: Fixture.load(fixture)), lift: .bench).map(\.count)
        #expect(result.sets.map(\.reps.count) == expected)
    }

    /// The owner confirmed that no rep of 6878 goes down during the press.
    @Test func recording6878HasNoDownwardPress() async throws {
        let result = try #require(try await analyze(Recordings.bench6878, fixture: "bench-6878", mode: .ipf))
        let reps = result.sets.flatMap(\.reps)
        #expect(reps.count == 10)
        #expect(!reps.contains { $0.verdict?.failures.contains { $0.criterion == .benchNoDownwardPress } == true })
    }

    /// The bar rolls in the hands and the plate blurs during a pull; the plate must stay tracked through every rep.
    @Test(arguments: Recordings.deadlifts) func deadliftFromTheSideKeepsEveryRep(_ clip: Recordings.Deadlift) async throws {
        let outcome = try await LiftAnalyzer().analyze(clip.url, options: AnalysisOptions(lift: .deadlift, mode: .training),
                                                       seed: clip.plate) { _ in }
        guard case .done(let result) = outcome else { Issue.record("asked for a tap"); return }
        let reps = result.sets.flatMap(\.reps)
        #expect(reps.count == clip.reps)
        #expect(reps.allSatisfy { (0.4...0.8).contains($0.metrics.rangeMeters) })
    }
}
