import CoreGraphics
import Foundation
import ThreeWhitesKit
@testable import ThreeWhitesCore

func sampleVerdict(_ color: VerdictColor, reason: String? = nil, note: String? = nil, notAssessed: String? = nil) -> RepVerdict {
    var criteria: [CriterionResult] = []
    if let reason { criteria.append(CriterionResult(.benchMotionlessPause, .failed(reason: reason))) }
    if let note { criteria.append(CriterionResult(.benchMotionlessPause, .passed(note: note))) }
    if let notAssessed { criteria.append(CriterionResult(.benchElbowsBelowShoulders, .notAssessed(reason: notAssessed))) }
    if criteria.isEmpty { criteria.append(CriterionResult(.benchNoDownwardPress, .passed(note: nil))) }
    return RepVerdict(color: color, criteria: criteria)
}

/// A set whose reps have the given mean velocities and (in IPF mode) verdicts.
func sampleSet(velocities: [Double] = [0.45, 0.4, 0.33], verdicts: [RepVerdict?]? = nil, range: Double = 0.41,
               sticking: Double? = nil, drift: Double = 0.05, spread: Double = 0, start: Double = 2) -> SetAnalysis {
    let reps = velocities.enumerated().map { index, velocity in
        RepAnalysis(phases: RepPhases(start: index * 90, turn: index * 90 + 30, pauseStart: index * 90 + 30,
                                      pauseEnd: index * 90 + 45, end: index * 90 + 80),
                    metrics: RepMetrics(rangeMeters: range, eccentricSeconds: 1, pauseSeconds: 0.5, concentricSeconds: 1,
                                        meanVelocity: velocity, peakVelocity: velocity * 1.6,
                                        stickingPoint: sticking.map { StickingPoint(heightAboveTurnMeters: $0, fractionOfRange: $0 / range, minVelocity: 0.1) },
                                        horizontalDriftMeters: drift),
                    verdict: verdicts?[index] ?? nil)
    }
    return SetAnalysis(reps: reps, metrics: SetMetrics(reps: reps.map(\.metrics), pathSpreadMeters: spread),
                       timeRange: start...Double(velocities.count) * 3 + start,
                       barPath: [BarPathSample(time: 1.5, x: 0.4, y: 0.6), BarPathSample(time: 3, x: 0.41, y: 0.5)])
}

func sampleResult(sets: [SetAnalysis], notes: [AnalysisNote] = []) -> AnalysisResult {
    AnalysisResult(sets: sets, trackingConfidence: 0.9, scaleAdjusted: false, notes: notes, fps: 60,
                   frameSize: CGSize(width: 540, height: 960))
}

func sampleStored(_ set: SetAnalysis = sampleSet()) -> StoredSetAnalysis {
    StoredSetAnalysis.sets(from: sampleResult(sets: [set]))[0]
}
