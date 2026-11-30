import CoreGraphics

public enum BodyInsight: Equatable, Sendable {
    /// The torso tips forward early in the drive: the hips rise before the shoulders.
    case hipsRiseFirst
    /// The torso starts the drive at a clearly different angle than in the first rep.
    case startDiffersFromFirstRep

    public func text(for lift: Lift) -> String {
        switch self {
        case .hipsRiseFirst:
            String(localized: "Biodra uciekają w górę przed barkami", bundle: KitStrings.bundle)
        case .startDiffersFromFirstRep where lift == .deadlift:
            String(localized: "Pozycja startowa inna niż w 1. powtórzeniu", bundle: KitStrings.bundle)
        case .startDiffersFromFirstRep:
            String(localized: "Pozycja w dole inna niż w 1. powtórzeniu", bundle: KitStrings.bundle)
        }
    }
}

public enum BodyInsights {
    static let hipsFirstLeanDegrees = 8.0
    static let earlyDriveFraction = 1.0 / 3
    static let startDriftDegrees = 8.0

    public static func insights(for rep: RepAnalysis, in reps: [RepAnalysis], lift: Lift, fps: Double,
                                frameSize: CGSize) -> [BodyInsight] {
        guard lift != .bench, let torso = torsoSeries(rep, frameSize: frameSize) else { return [] }
        var result: [BodyInsight] = []
        let start = driveStart(rep, lift: lift, fps: fps)
        let early = start + earlyDriveFraction * (Double(rep.phases.end) / fps - start)
        if let before = BodyAngles.value(at: start, in: torso), let after = BodyAngles.value(at: early, in: torso),
           after - before >= hipsFirstLeanDegrees {
            result.append(.hipsRiseFirst)
        }
        if let first = reps.first, first != rep, let firstTorso = torsoSeries(first, frameSize: frameSize),
           let reference = BodyAngles.value(at: driveStart(first, lift: lift, fps: fps), in: firstTorso),
           let own = BodyAngles.value(at: start, in: torso), abs(own - reference) >= startDriftDegrees {
            result.append(.startDiffersFromFirstRep)
        }
        return result
    }

    private static func torsoSeries(_ rep: RepAnalysis, frameSize: CGSize) -> [AngleSample]? {
        rep.body.map { BodyAngles.series(.torso, in: $0, frameSize: frameSize) }
    }

    /// Where the bar starts going up: off the floor in a deadlift, out of the bottom otherwise.
    private static func driveStart(_ rep: RepAnalysis, lift: Lift, fps: Double) -> Double {
        Double(lift == .deadlift ? rep.phases.start : rep.phases.pauseEnd) / fps
    }
}
