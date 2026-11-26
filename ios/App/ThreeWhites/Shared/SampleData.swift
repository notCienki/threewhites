import Foundation
import SwiftData
import ThreeWhitesCore
import ThreeWhitesKit

/// A few saved sets for screenshots and previews (`-sampleData YES`).
enum SampleData {
    @MainActor
    static func populate(_ context: ModelContext) {
        let now = Date.now
        add(context, lift: .bench, mode: .ipf, date: now.addingTimeInterval(-1800), weight: 120, velocities: [0.44, 0.37, 0.27],
            verdicts: [.white, .white, .red], sticking: 0.16)
        for daysAgo in [7.0, 9, 11] {
            add(context, lift: .bench, mode: .training, date: now.addingTimeInterval(-daysAgo * 86_400), weight: 120,
                velocities: [0.42, 0.36, 0.3], sticking: 0.12)
        }
        add(context, lift: .squat, mode: .training, date: now.addingTimeInterval(-2 * 86_400), weight: 180, velocities: [0.52, 0.47, 0.4])
        add(context, lift: .deadlift, mode: .training, date: now.addingTimeInterval(-4 * 86_400), weight: 220, velocities: [0.41, 0.33])
        if ProcessInfo.processInfo.arguments.contains("-manySets") {
            for index in 0..<200 {
                add(context, lift: Lift.allCases[index % 3], mode: index.isMultiple(of: 2) ? .ipf : .training,
                    date: now.addingTimeInterval(-Double(index + 5) * 43_200), weight: 100 + Double(index % 20) * 2.5,
                    velocities: [0.5, 0.45, 0.38], verdicts: [.white, .white, index.isMultiple(of: 7) ? .red : .white])
            }
        }
        try? context.save()
    }

    /// Two unsaved bench sets from one recording, to try the save flow.
    @MainActor
    static func draft(_ context: ModelContext) -> [LiftSet] {
        let sets = [([0.48, 0.42, 0.31], [VerdictColor.white, .white, .red]), ([0.36, 0.3], [VerdictColor.white, .white])]
            .enumerated().map { index, data in
                LiftSet(date: .now, lift: .bench, mode: .ipf, video: .local(fileName: "sample.mov"),
                        analysis: stored(velocities: data.0, verdicts: data.1), setIndex: index, setCount: 2)
            }
        sets.forEach(context.insert)
        try? context.save()
        return sets
    }

    private static func add(_ context: ModelContext, lift: Lift, mode: AnalysisMode, date: Date, weight: Double,
                            velocities: [Double], verdicts: [VerdictColor]? = nil, sticking: Double? = nil) {
        let set = LiftSet(date: date, lift: lift, mode: mode, video: .local(fileName: "sample.mov"),
                          analysis: stored(velocities: velocities, verdicts: verdicts, sticking: sticking), setIndex: 0, setCount: 1)
        set.weightKg = weight
        set.status = .saved
        context.insert(set)
    }

    static func stored(velocities: [Double], verdicts: [VerdictColor]?, sticking: Double? = nil) -> StoredSetAnalysis {
        let reps = velocities.enumerated().map { index, velocity in
            let color = verdicts?[index]
            let criteria = color == .red
                ? [CriterionResult(.benchMotionlessPause, .failed(reason: String(localized: "Pauza za krótka: \((0.12).formatted(.number.precision(.fractionLength(2)))) s", bundle: KitStrings.bundle)))]
                : [CriterionResult(.benchMotionlessPause, .passed(note: index == 1 ? String(localized: "Pauza na granicy", bundle: KitStrings.bundle) : nil))]
            return RepAnalysis(phases: RepPhases(start: index * 150, turn: index * 150 + 50, pauseStart: index * 150 + 50,
                                                 pauseEnd: index * 150 + 80, end: index * 150 + 130),
                               metrics: RepMetrics(rangeMeters: 0.41, eccentricSeconds: 0.9, pauseSeconds: 0.5,
                                                   concentricSeconds: 0.41 / velocity, meanVelocity: velocity,
                                                   peakVelocity: velocity * 1.7,
                                                   stickingPoint: sticking.map { StickingPoint(heightAboveTurnMeters: $0, fractionOfRange: $0 / 0.41,
                                                                                               minVelocity: 0.12) },
                                                   horizontalDriftMeters: 0.06),
                               verdict: color.map { RepVerdict(color: $0, criteria: criteria) })
        }
        let set = SetAnalysis(reps: reps, metrics: SetMetrics(reps: reps.map(\.metrics)),
                              timeRange: 1...Double(velocities.count) * 2.5 + 1, barPath: [])
        return StoredSetAnalysis(set: set, fps: 60, frameSize: CGSize(width: 540, height: 960), notes: [],
                                 trackingConfidence: 0.9, scaleAdjusted: false)
    }
}
