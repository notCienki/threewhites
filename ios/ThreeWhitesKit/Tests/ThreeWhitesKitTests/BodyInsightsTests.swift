import CoreGraphics
import Testing
@testable import ThreeWhitesKit

@Suite struct BodyInsightsTests {
    private let fps = 30.0
    private let size = CGSize(width: 540, height: 960)

    /// Drive from frame 63 (2.1 s) to 90 (3.0 s); a deadlift pulls from frame 30 (1.0 s).
    private func rep(_ body: [BodyFrame]?) -> RepAnalysis {
        RepAnalysis(phases: RepPhases(start: 30, turn: 60, pauseStart: 60, pauseEnd: 63, end: 90),
                    metrics: RepMetrics(rangeMeters: 0.5, eccentricSeconds: 1, pauseSeconds: 0.1, concentricSeconds: 1,
                                        meanVelocity: 0.5, peakVelocity: 0.8, stickingPoint: nil),
                    verdict: nil, body: body)
    }

    private func insights(_ rep: RepAnalysis, in reps: [RepAnalysis]? = nil, lift: Lift) -> [BodyInsight] {
        BodyInsights.insights(for: rep, in: reps ?? [rep], lift: lift, fps: fps, frameSize: size)
    }

    @Test func hipsShootingUpOutOfTheHoleAreFlagged() {
        let squat = rep([leg(2.1, knee: 75, torso: 35), leg(2.4, knee: 100, torso: 48), leg(3.0, knee: 176, torso: 5)])
        #expect(insights(squat, lift: .squat) == [.hipsRiseFirst])
    }

    @Test func chestLeadingTheDriveIsFine() {
        let squat = rep([leg(2.1, knee: 75, torso: 35), leg(2.4, knee: 100, torso: 30), leg(3.0, knee: 176, torso: 5)])
        #expect(insights(squat, lift: .squat).isEmpty)
    }

    @Test func deadliftIsJudgedFromTheFloor() {
        let pull = rep([leg(1.0, knee: 110, torso: 50), leg(1.7, knee: 160, torso: 62), leg(3.0, knee: 176, torso: 3)])
        #expect(insights(pull, lift: .deadlift) == [.hipsRiseFirst])
    }

    @Test func startPositionDriftingFromTheFirstRepIsFlagged() {
        let first = rep([leg(1.0, knee: 110, torso: 50), leg(1.7, knee: 140, torso: 50)])
        let later = rep([leg(1.0, knee: 120, torso: 61), leg(1.7, knee: 150, torso: 61)])
        #expect(insights(first, in: [first, later], lift: .deadlift).isEmpty)
        #expect(insights(later, in: [first, later], lift: .deadlift) == [.startDiffersFromFirstRep])
    }

    @Test func noBodyNoInsights() {
        #expect(insights(rep(nil), lift: .squat).isEmpty)
        #expect(insights(rep([leg(2.1, knee: 75, torso: 35), leg(2.4, knee: 100, torso: 60)]), lift: .bench).isEmpty)
    }
}
