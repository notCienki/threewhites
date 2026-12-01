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
        #expect(adjusted.notes == [.scaleAdjusted])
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

    /// Side-on, the deadlift plate stands on the floor against the legs and its outline is lost in them;
    /// guessing picks a knee or a stored plate, so the lifter points at it once instead.
    @Test func deadliftAsksForATapInsteadOfGuessing() async throws {
        let outcome = try await LiftAnalyzer().analyze(try await TestVideo.benchLikeDisk(reps: 1),
                                                       options: AnalysisOptions(lift: .deadlift, mode: .training)) { _ in }
        guard case .needsPlateTap(_, let image) = outcome else { Issue.record("a deadlift should ask for a tap"); return }
        #expect(image.width == 540)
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

    @Test func plateThatNeverMovesGivesNoRepsNote() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 0), mode: .training,
                                                         seed: TestVideo.benchSeed) else { Issue.record(); return }
        #expect(result.sets.isEmpty)
        #expect(result.notes == [.noRepsFound])
    }

    @Test func seedOutsideThePlateGivesSeedLost() async throws {
        let seed = PlateSeed(frameIndex: 0, center: CGPoint(x: 450, y: 120), radius: 60)
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 1), mode: .training,
                                                         seed: seed) else { Issue.record(); return }
        #expect(result.notes.contains(.seedLost))
    }

    @Test func resultRoundTripsThroughJSON() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 2), mode: .ipf,
                                                         seed: TestVideo.benchSeed) else { Issue.record(); return }
        let decoded = try JSONDecoder().decode(AnalysisResult.self, from: JSONEncoder().encode(result))
        #expect(decoded == result)
    }

    @Test func barPathCoversTheSet() async throws {
        guard case .done(let result) = try await analyze(try await TestVideo.benchLikeDisk(reps: 2), mode: .training,
                                                         seed: TestVideo.benchSeed), let set = result.sets.first else { Issue.record(); return }
        let path = set.barPath
        #expect((path.first?.time ?? .infinity) <= set.timeRange.lowerBound)
        #expect((path.last?.time ?? 0) >= set.timeRange.upperBound)
        #expect(path.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        #expect(result.fps == 30)
        #expect(result.frameSize == CGSize(width: 540, height: 960))
    }

    @Test func cancelledAnalysisThrows() async throws {
        let url = try await TestVideo.benchLikeDisk(reps: 3)
        let task = Task { try await LiftAnalyzer().analyze(url, options: AnalysisOptions(lift: .bench, mode: .training),
                                                           seed: TestVideo.benchSeed) { _ in } }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func variableFrameRateKeepsTiming() async throws {
        let (url, seed) = try await TestVideo.variableFrameRateRise()
        let reader = try await VideoFrameReader(url: url)
        let signal = TrajectoryCleaner.signal(from: try PlateTracker.track(source: reader, seed: seed))
        let velocities = signal.velocity.dropFirst(20).dropLast(20).compactMap { $0 }
        #expect(!velocities.isEmpty)
        #expect(velocities.allSatisfy { abs($0 - 0.5) < 0.03 })
    }

    /// Decoding blocks its thread; running it on the shared concurrency pool starves every other task.
    @Test(.timeLimit(.minutes(1))) func manyAnalysesAtOnceDoNotStarveEachOther() async throws {
        let url = try await TestVideo.benchLikeDisk(reps: 1)
        let count = ProcessInfo.processInfo.activeProcessorCount + 4
        let finished = try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<count {
                group.addTask {
                    let outcome = try await LiftAnalyzer().analyze(url, options: AnalysisOptions(lift: .bench, mode: .training),
                                                                   seed: TestVideo.benchSeed) { _ in }
                    if case .done = outcome { return true }
                    return false
                }
            }
            return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(finished == count)
    }

    /// Vision can fail (no neural engine in the simulator, memory pressure): the user is asked to tap the plate instead.
    @Test func failingPlateDetectionAsksForATap() async throws {
        struct BrokenFinder: PlateCandidateFinding {
            func candidates(in frame: GrayFrame, color: CGImage?) throws -> [PlateCandidate] { throw CancellationError() }
        }
        let outcome = try await LiftAnalyzer(finder: BrokenFinder())
            .analyze(try await TestVideo.benchLikeDisk(reps: 1), options: AnalysisOptions(lift: .bench, mode: .training)) { _ in }
        guard case .needsPlateTap = outcome else { Issue.record("\(outcome)"); return }
    }
}
