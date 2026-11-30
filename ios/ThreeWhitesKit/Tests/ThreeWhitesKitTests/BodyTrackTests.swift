import CoreGraphics
import Foundation
import Testing
@testable import ThreeWhitesKit

@Suite struct BodyTrackTests {
    private let size = CGSize(width: 540, height: 960)

    @Test func bodyFrameKeepsTheSideFacingTheCamera() {
        let pose = PoseFrame(frameIndex: 0, joints: [
            .leftShoulder: CGPoint(x: 270, y: 300), .leftHip: CGPoint(x: 270, y: 480),
            .leftKnee: CGPoint(x: 324, y: 672), .rightKnee: CGPoint(x: 100, y: 100)
        ])
        let frame = BodyFrame(pose, time: 1.5, frameSize: size)
        #expect(frame.time == 1.5)
        #expect(frame.parts[.knee] == BodyPoint(x: 0.6, y: 0.7))
        #expect(frame.parts[.shoulder] == BodyPoint(x: 0.5, y: 0.3125))
        #expect(frame.parts[.ankle] == nil)
    }

    @Test func headFallsBackToTheNose() {
        let pose = PoseFrame(frameIndex: 0, joints: [.nose: CGPoint(x: 54, y: 96)])
        #expect(BodyFrame(pose, time: 0, frameSize: size).parts[.head] == BodyPoint(x: 0.1, y: 0.1))
    }

    /// The video starts half a second before the rep, so the body does too.
    @Test func windowCoversTheRepAtAboutFifteenFramesPerSecond() {
        let rep = RepPhases(start: 100, turn: 130, pauseStart: 130, pauseEnd: 130, end: 160)
        let frames = BodyTrack.frames(for: rep, lockout: 170, fps: 30, frameCount: 1000)
        #expect(frames.first == 85)
        #expect(frames.last.map { $0 >= 170 } == true)
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $1 - $0 == 2 })
    }

    @Test func windowStaysInsideTheVideo() {
        let rep = RepPhases(start: 3, turn: 20, pauseStart: 20, pauseEnd: 20, end: 40)
        let frames = BodyTrack.frames(for: rep, lockout: 58, fps: 60, frameCount: 60)
        #expect(frames.first == 0)
        #expect(frames.last.map { $0 <= 59 } == true)
    }

    @Test func bodyBetweenTwoSamplesIsInterpolated() {
        let frames = [BodyFrame(time: 1.0, parts: [.knee: BodyPoint(x: 0.2, y: 0.5), .hip: BodyPoint(x: 0.3, y: 0.4)]),
                      BodyFrame(time: 1.1, parts: [.knee: BodyPoint(x: 0.4, y: 0.7)])]
        let frame = BodyTrack.frame(at: 1.025, in: frames)
        #expect(frame.map { abs(($0.parts[.knee]?.x ?? 0) - 0.25) < 1e-9 } == true)
        #expect(frame?.parts[.hip] == BodyPoint(x: 0.3, y: 0.4))
    }

    @Test func noBodyAcrossALongGap() {
        let frames = [BodyFrame(time: 1.0, parts: [.knee: BodyPoint(x: 0.2, y: 0.5)]),
                      BodyFrame(time: 2.0, parts: [.knee: BodyPoint(x: 0.4, y: 0.7)])]
        #expect(BodyTrack.frame(at: 1.5, in: frames) == nil)
        #expect(BodyTrack.frame(at: 1.04, in: frames)?.parts[.knee] == BodyPoint(x: 0.2, y: 0.5))
        #expect(BodyTrack.frame(at: 0.5, in: frames) == nil)
    }

    @Test func repsSavedBeforeBodyTrackingStillDecode() throws {
        let rep = RepAnalysis(phases: RepPhases(start: 0, turn: 1, pauseStart: 1, pauseEnd: 1, end: 2),
                              metrics: RepMetrics(rangeMeters: 0.4, eccentricSeconds: 1, pauseSeconds: 0, concentricSeconds: 1,
                                                  meanVelocity: 0.4, peakVelocity: 0.6, stickingPoint: nil),
                              verdict: nil)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(rep)) as? [String: Any])
        json.removeValue(forKey: "body")
        let decoded = try JSONDecoder().decode(RepAnalysis.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.body == nil)
    }

    @Test func everyAnalysedRepCarriesItsBodyTrack() async throws {
        let outcome = try await LiftAnalyzer().analyze(try await TestVideo.benchLikeDisk(reps: 2),
                                                       options: AnalysisOptions(lift: .bench, mode: .training),
                                                       seed: TestVideo.benchSeed) { _ in }
        guard case .done(let result) = outcome else { Issue.record("expected a result"); return }
        #expect(result.sets.flatMap(\.reps).allSatisfy { $0.body != nil })
    }
}
