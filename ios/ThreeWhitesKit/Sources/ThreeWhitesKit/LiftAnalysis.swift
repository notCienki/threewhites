import CoreGraphics
import Foundation

public enum AnalysisMode: Sendable {
    case training, ipf
}

public struct AnalysisOptions: Sendable {
    public var lift: Lift
    public var mode: AnalysisMode
    public var plateDiameterMeters: Double
    public var typicalRangeMeters: Double?

    public init(lift: Lift, mode: AnalysisMode, plateDiameterMeters: Double = 0.45, typicalRangeMeters: Double? = nil) {
        self.lift = lift
        self.mode = mode
        self.plateDiameterMeters = plateDiameterMeters
        self.typicalRangeMeters = typicalRangeMeters
    }
}

public struct RepAnalysis: Sendable {
    public let phases: RepPhases
    public let metrics: RepMetrics
    public let verdict: RepVerdict?
}

public struct SetAnalysis: Sendable {
    public let reps: [RepAnalysis]
    public let metrics: SetMetrics
    public let timeRange: ClosedRange<Double>
}

public struct AnalysisResult: Sendable {
    public let sets: [SetAnalysis]
    public let trackingConfidence: Double
    public let scaleAdjusted: Bool
    public let notes: [String]
}

public enum AnalysisOutcome: @unchecked Sendable {
    case done(AnalysisResult)
    case needsPlateTap(frameIndex: Int, image: CGImage)
}

/// Runs the whole analysis of one recording: plate, bar path, reps, sets, metrics and, in IPF mode, verdicts.
public actor LiftAnalyzer {
    static let detectionSeconds = 8.0
    static let detectionFps = 10.0
    static let detectionImages = 6
    static let minRepScore = 0.6
    static let minRepCoverage = 0.8
    static let deadliftPoseStepSeconds = 0.25
    static let rescaledConfidence = 0.8

    public init() {}

    public func analyze(_ url: URL, options: AnalysisOptions, seed: PlateSeed? = nil,
                        progress: @Sendable (Double) -> Void) async throws -> AnalysisOutcome {
        let reader = try await VideoFrameReader(url: url)
        progress(0.05)
        let plate: PlateSeed
        if let seed {
            plate = seed
        } else {
            switch try await detectPlate(reader) {
            case .found(let found, _): plate = found
            case .needsTap(let frameIndex): return .needsPlateTap(frameIndex: frameIndex, image: try await reader.color(at: frameIndex))
            }
        }
        progress(0.15)
        let trajectory = try PlateTracker.track(source: reader, seed: plate)
        progress(0.75)

        var notes: [String] = []
        var diameter = options.plateDiameterMeters
        var signal = TrajectoryCleaner.signal(from: trajectory, plateDiameterMeters: diameter)
        var candidates = RepSegmenter.reps(in: signal, lift: options.lift)
        let firstSet = SetSegmenter.sets(candidates.filter { Self.isReliable($0, points: trajectory.points) },
                                         in: signal, lift: options.lift).first ?? []
        let calibration = ScaleCalibrator.calibrated(metersPerPixel: signal.metersPerPixel,
                                                     measuredRange: Self.medianRange(firstSet, in: signal, lift: options.lift),
                                                     typicalRange: options.typicalRangeMeters)
        if calibration.adjusted {
            diameter *= calibration.metersPerPixel / signal.metersPerPixel
            signal = TrajectoryCleaner.signal(from: trajectory, plateDiameterMeters: diameter)
            candidates = RepSegmenter.reps(in: signal, lift: options.lift)
            notes.append(String(localized: "Skala poprawiona na podstawie zakresu ruchu", bundle: .module))
        }
        let reps = candidates.filter { Self.isReliable($0, points: trajectory.points) }
        if reps.count < candidates.count {
            notes.append(String(localized: "Pominięto ruch z zasłoniętym talerzem", bundle: .module))
        }
        let groups = SetSegmenter.sets(reps, in: signal, lift: options.lift)
        let confidence = Self.trackingConfidence(groups, points: trajectory.points) * (calibration.adjusted ? Self.rescaledConfidence : 1)

        let poses = options.mode == .ipf
            ? try await PoseExtractor.poses(reader: reader, frames: Self.poseFrames(reps, lift: options.lift, signal: signal),
                                            lift: options.lift, nearBar: Self.barPosition(trajectory))
            : []
        progress(0.95)

        let sets = groups.map { group in
            let analyses = group.map { rep in
                RepAnalysis(phases: rep, metrics: RepMetrics.measure(rep, in: signal, lift: options.lift),
                            verdict: options.mode == .ipf
                                ? Self.verdict(rep, signal: signal, poses: poses, trajectory: trajectory, lift: options.lift, confidence: confidence)
                                : nil)
            }
            return SetAnalysis(reps: analyses, metrics: SetMetrics(reps: analyses.map(\.metrics)),
                               timeRange: Double(group.first?.start ?? 0) / signal.fps...Double(group.last?.end ?? 0) / signal.fps)
        }
        progress(1)
        return .done(AnalysisResult(sets: sets, trackingConfidence: confidence, scaleAdjusted: calibration.adjusted, notes: notes))
    }

    /// A rep is trusted only when the plate was seen, and matched well, through the whole movement.
    static func isReliable(_ rep: RepPhases, points: [TrackedPoint?]) -> Bool {
        let window = points[rep.start...min(rep.end, points.count - 1)]
        let tracked = window.compactMap { $0 }
        guard !tracked.isEmpty else { return false }
        let coverage = Double(tracked.count) / Double(window.count)
        let score = tracked.map(\.score).reduce(0, +) / Double(tracked.count)
        return coverage >= minRepCoverage && score >= minRepScore
    }

    private func detectPlate(_ reader: VideoFrameReader) async throws -> PlateSelection {
        let step = max(1, Int((reader.info.fps / Self.detectionFps).rounded()))
        var sample: [GrayFrame] = []
        try reader.read(range: 0..<min(reader.info.frameCount, Int(Self.detectionSeconds * reader.info.fps))) { frame in
            if frame.index % step == 0 { sample.append(frame) }
        }
        let finder = ContourCandidateFinder()
        var candidates: [PlateCandidate] = []
        let stride = max(1, sample.count / Self.detectionImages)
        for frame in Swift.stride(from: 0, to: sample.count, by: stride).map({ sample[$0] }) {
            candidates += try finder.candidates(in: frame, color: try await reader.color(at: frame.index))
        }
        return PlateSelector.select(candidates: candidates, frames: sample)
    }

    private static func medianRange(_ reps: [RepPhases], in signal: BarSignal, lift: Lift) -> Double {
        let ranges = reps.map { RepMetrics.measure($0, in: signal, lift: lift).rangeMeters }.sorted()
        return ranges.isEmpty ? 0 : ranges[ranges.count / 2]
    }

    private static func trackingConfidence(_ sets: [[RepPhases]], points: [TrackedPoint?]) -> Double {
        let windows = sets.compactMap { set -> ArraySlice<TrackedPoint?>? in
            guard let first = set.first, let last = set.last else { return nil }
            return points[first.start...min(last.end, points.count - 1)]
        }
        let all = windows.flatMap { $0 }
        let tracked = all.compactMap { $0 }
        guard !tracked.isEmpty else { return 0 }
        return Double(tracked.count) / Double(all.count) * tracked.map(\.score).reduce(0, +) / Double(tracked.count)
    }

    private static func poseFrames(_ reps: [RepPhases], lift: Lift, signal: BarSignal) -> [Int] {
        let step = max(1, Int(deadliftPoseStepSeconds * signal.fps))
        let frames = reps.flatMap { rep in
            [rep.start, rep.turn, rep.end, PoseCriteria.lockoutFrame(rep, in: signal)]
                + (lift == .deadlift ? Array(Swift.stride(from: rep.start, to: rep.end, by: step)) : [])
        }
        return Array(Set(frames)).sorted()
    }

    /// Plate centre per frame, bridging gaps up to the cleaner's limit so a briefly lost plate still identifies the lifter.
    static func barPosition(_ trajectory: Trajectory) -> @Sendable (Int) -> CGPoint? {
        let points = trajectory.points
        let maxGap = Int(TrajectoryCleaner.maxGapSeconds * trajectory.fps)
        return { index in
            guard points.indices.contains(index) else { return nil }
            if let point = points[index] { return CGPoint(x: point.x, y: point.y) }
            guard let before = points[max(0, index - maxGap - 1)..<index].lastIndex(where: { $0 != nil }),
                  let after = points[(index + 1)..<min(points.count, index + maxGap + 2)].firstIndex(where: { $0 != nil }),
                  after - before - 1 <= maxGap, let a = points[before], let b = points[after] else { return nil }
            let t = Double(index - before) / Double(after - before)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }

    private static func verdict(_ rep: RepPhases, signal: BarSignal, poses: [PoseFrame], trajectory: Trajectory,
                                lift: Lift, confidence: Double) -> RepVerdict {
        let criteria = BarPathCriteria.evaluate(rep, in: signal, lift: lift)
            + PoseCriteria.evaluate(lift: lift, rep: rep, signal: signal, poses: poses, bar: barPosition(trajectory))
        return IPFJudge.verdict(criteria, trackingConfidence: confidence)
    }
}
