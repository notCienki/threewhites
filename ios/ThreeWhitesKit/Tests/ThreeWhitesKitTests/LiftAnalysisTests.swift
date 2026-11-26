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

    @Test func rescaledAnalysisIsLessConfident() async throws {
        let url = try await TestVideo.benchLikeDisk(reps: 2)
        let typical = 0.41 * 0.75
        let rescaled = try await LiftAnalyzer().analyze(url, options: AnalysisOptions(lift: .bench, mode: .training, typicalRangeMeters: typical),
                                                        seed: TestVideo.benchSeed) { _ in }
        guard case .done(let plain) = try await analyze(url, mode: .training, seed: TestVideo.benchSeed),
              case .done(let adjusted) = rescaled else { Issue.record(); return }
        #expect(adjusted.scaleAdjusted)
        #expect(adjusted.sets.first?.reps.allSatisfy { abs($0.metrics.rangeMeters - typical) < 0.02 } == true)
        #expect(adjusted.trackingConfidence < plain.trackingConfidence * 0.9)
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

    @Test func barPositionIsInterpolatedAcrossShortGaps() {
        var points = (0..<60).map { TrackedPoint(x: 100, y: Double($0), score: 0.9) as TrackedPoint? }
        for index in 20..<30 { points[index] = nil }
        var lost = points
        for index in 20..<50 { lost[index] = nil }
        let bar = LiftAnalyzer.barPosition(Trajectory(fps: 60, frameWidth: 540, plateRadiusPx: 80, points: points))
        #expect(bar(25).map { abs($0.y - 25) < 0.01 } == true)
        #expect(LiftAnalyzer.barPosition(Trajectory(fps: 60, frameWidth: 540, plateRadiusPx: 80, points: lost))(35) == nil)
    }
}
