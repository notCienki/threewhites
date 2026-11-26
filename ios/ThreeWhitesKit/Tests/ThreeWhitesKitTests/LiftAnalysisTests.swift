import CoreGraphics
import Foundation
import Testing
@testable import ThreeWhitesKit

@Suite struct LiftAnalysisTests {
    private func analyze(_ url: URL, mode: AnalysisMode, seed: PlateSeed?) async throws -> AnalysisOutcome {
        try await LiftAnalyzer().analyze(url, options: AnalysisOptions(lift: .bench, mode: mode), seed: seed) { _ in }
    }

    @Test func syntheticVideoEndToEnd() async throws {
        let outcome = try await analyze(try await TestVideo.benchLikeDisk(reps: 3), mode: .training, seed: TestVideo.benchSeed)
        guard case .done(let result) = outcome else { Issue.record("expected a result"); return }
        #expect(result.sets.count == 1)
        #expect(result.sets.first?.reps.count == 3)
        #expect(result.sets.first?.reps.allSatisfy { abs($0.metrics.rangeMeters - 0.41) < 0.02 } == true)
        #expect(result.trackingConfidence > 0.8)
    }

    @Test func trainingModeHasNoVerdict() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 1), mode: .training,
                                                         seed: TestVideo.benchSeed) else { Issue.record(); return }
        #expect(result.sets.flatMap(\.reps).allSatisfy { $0.verdict == nil })
    }

    @Test func ipfModeJudgesEveryRepAndSaysTheLifterIsNotVisible() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 2), mode: .ipf,
                                                         seed: TestVideo.benchSeed) else { Issue.record(); return }
        let verdicts = result.sets.flatMap(\.reps).compactMap(\.verdict)
        #expect(verdicts.count == 2)
        #expect(verdicts.allSatisfy { $0.color == .white })
        #expect(verdicts.allSatisfy { $0.notAssessed.contains { $0.criterion == .benchElbowsBelowShoulders } })
    }

    @Test func videoWithoutAPlateAsksForATap() async throws {
        guard case .needsPlateTap(_, let image) = try await analyze(try await TestVideo.featureless(), mode: .training, seed: nil) else {
            Issue.record("a video with no plate should ask for a tap"); return
        }
        #expect(image.width == 540)
    }

    @Test func setTimeRangeCoversItsReps() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 2), mode: .training,
                                                         seed: TestVideo.benchSeed), let set = result.sets.first else { Issue.record(); return }
        #expect(set.timeRange.lowerBound > 2 && set.timeRange.upperBound < 9)
    }

    @Test func repTrackedWithPoorMatchesIsUnreliable() {
        let rep = RepPhases(start: 10, turn: 20, pauseStart: 20, pauseEnd: 22, end: 30)
        let good = (0..<40).map { _ in TrackedPoint(x: 0, y: 0, score: 0.9) as TrackedPoint? }
        var poor = good
        for index in 12..<28 { poor[index] = TrackedPoint(x: 0, y: 0, score: 0.45) }
        var gappy = good
        for index in 12..<22 { gappy[index] = nil }
        var blurred = good
        for index in 14..<17 { blurred[index] = nil }
        #expect(LiftAnalyzer.isReliable(rep, points: good))
        #expect(LiftAnalyzer.isReliable(rep, points: blurred))
        #expect(!LiftAnalyzer.isReliable(rep, points: poor))
        #expect(!LiftAnalyzer.isReliable(rep, points: gappy))
    }
}
