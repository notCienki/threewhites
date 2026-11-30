import CoreGraphics
import Foundation

public enum AnalysisMode: String, Codable, Sendable {
    case training, ipf
}

/// Something the user should know about how the recording was measured.
public enum AnalysisNote: String, Codable, Sendable {
    case scaleAdjusted, occludedMovementSkipped, noRepsFound, seedLost

    public var text: String {
        switch self {
        case .scaleAdjusted: String(localized: "Skala poprawiona na podstawie zakresu ruchu", bundle: KitStrings.bundle)
        case .occludedMovementSkipped: String(localized: "Pominięto ruch z zasłoniętym talerzem", bundle: KitStrings.bundle)
        case .noRepsFound: String(localized: "Nie znaleziono powtórzeń", bundle: KitStrings.bundle)
        case .seedLost: String(localized: "Talerz zgubiony zaraz po stuknięciu", bundle: KitStrings.bundle)
        }
    }
}

/// Plate centre at a moment of the video, normalised to the analysed frame (0...1, y down).
public struct BarPathSample: Codable, Equatable, Sendable {
    public let time: Double
    public let x: Double
    public let y: Double

    public init(time: Double, x: Double, y: Double) {
        self.time = time
        self.x = x
        self.y = y
    }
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

public struct RepAnalysis: Codable, Equatable, Sendable {
    public let phases: RepPhases
    public let metrics: RepMetrics
    public let verdict: RepVerdict?
    /// The lifter's body through the rep; nil for reps analysed before the body was tracked.
    public let body: [BodyFrame]?

    public init(phases: RepPhases, metrics: RepMetrics, verdict: RepVerdict?, body: [BodyFrame]? = nil) {
        self.phases = phases
        self.metrics = metrics
        self.verdict = verdict
        self.body = body
    }
}

public struct SetAnalysis: Codable, Equatable, Sendable {
    public let reps: [RepAnalysis]
    public let metrics: SetMetrics
    public let timeRange: ClosedRange<Double>
    public let barPath: [BarPathSample]

    public init(reps: [RepAnalysis], metrics: SetMetrics, timeRange: ClosedRange<Double>, barPath: [BarPathSample]) {
        self.reps = reps
        self.metrics = metrics
        self.timeRange = timeRange
        self.barPath = barPath
    }
}

public struct AnalysisResult: Codable, Equatable, Sendable {
    public let sets: [SetAnalysis]
    public let trackingConfidence: Double
    public let scaleAdjusted: Bool
    public let notes: [AnalysisNote]
    public let fps: Double
    public let frameSize: CGSize

    public init(sets: [SetAnalysis], trackingConfidence: Double, scaleAdjusted: Bool, notes: [AnalysisNote], fps: Double, frameSize: CGSize) {
        self.sets = sets
        self.trackingConfidence = trackingConfidence
        self.scaleAdjusted = scaleAdjusted
        self.notes = notes
        self.fps = fps
        self.frameSize = frameSize
    }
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
    static let rescaledConfidence = 0.8
    static let seedCheckSeconds = 2.0
    static let minSeedCoverage = 0.1
    static let barPathMarginSeconds = 0.5
    static let barPathStride = 2

    /// Decoding and tracking block their thread for seconds, so they run on the analyzer's own queue
    /// rather than on the shared concurrency pool, which other tasks (and other analyses) need.
    private let queue = DispatchSerialQueue(label: "pl.threewhites.analysis", qos: .userInitiated)

    public nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    private let finder: any PlateCandidateFinding

    public init(finder: any PlateCandidateFinding = ContourCandidateFinder()) {
        self.finder = finder
    }

    public func analyze(_ url: URL, options: AnalysisOptions, seed: PlateSeed? = nil,
                        progress: @Sendable (Double) -> Void) async throws -> AnalysisOutcome {
        let reader = try await VideoFrameReader(url: url)
        progress(0.05)
        let plate: PlateSeed
        if let seed {
            plate = seed
        } else {
            switch try await detectPlate(reader) {
            // Side-on, the deadlift plate stands on the floor against the legs and its outline is lost in them:
            // what detection finds is a knee or a stored plate, so the lifter points at it once instead.
            case .found(let found, _) where options.lift == .deadlift:
                return .needsPlateTap(frameIndex: found.frameIndex, image: try await reader.color(at: found.frameIndex))
            case .found(let found, _): plate = found
            case .needsTap(let frameIndex): return .needsPlateTap(frameIndex: frameIndex, image: try await reader.color(at: frameIndex))
            }
        }
        progress(0.15)
        try Task.checkCancellation()
        let trajectory = try PlateTracker.track(source: reader, seed: plate) { Task.isCancelled }
        try Task.checkCancellation()
        progress(0.75)

        var notes: [AnalysisNote] = Self.isSeedLost(trajectory, seed: plate) ? [.seedLost] : []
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
            notes.append(.scaleAdjusted)
        }
        let reps = candidates.filter { Self.isReliable($0, points: trajectory.points) }
        if reps.count < candidates.count {
            notes.append(.occludedMovementSkipped)
        }
        let groups = SetSegmenter.sets(reps, in: signal, lift: options.lift)
        if groups.isEmpty { notes.append(.noRepsFound) }
        let confidence = Self.trackingConfidence(groups, points: trajectory.points) * (calibration.adjusted ? Self.rescaledConfidence : 1)

        let bodyFrames = reps.flatMap {
            BodyTrack.frames(for: $0, lockout: PoseCriteria.lockoutFrame($0, in: signal), fps: signal.fps, frameCount: reader.info.frameCount)
        }
        // Pose is best effort: a failing Vision request leaves the rep without a body, not the set without a result.
        let poses = (try? PoseExtractor.poses(reader: reader, frames: bodyFrames,
                                              lift: options.lift, nearBar: Self.barPosition(trajectory))) ?? []
        try Task.checkCancellation()
        progress(0.95)
        let frameSize = CGSize(width: reader.info.width, height: reader.info.height)

        let sets = groups.map { group in
            let analyses = group.map { rep in
                RepAnalysis(phases: rep, metrics: RepMetrics.measure(rep, in: signal, lift: options.lift),
                            verdict: options.mode == .ipf
                                ? Self.verdict(rep, signal: signal, poses: poses, trajectory: trajectory, lift: options.lift, confidence: confidence)
                                : nil,
                            body: Self.body(of: rep, poses: poses, signal: signal, frameCount: reader.info.frameCount, frameSize: frameSize))
            }
            let first = group.first?.start ?? 0, last = group.last?.end ?? 0
            return SetAnalysis(reps: analyses,
                               metrics: SetMetrics(reps: analyses.map(\.metrics),
                                                   pathSpreadMeters: RepMetrics.pathSpread(group, in: signal, lift: options.lift)),
                               timeRange: Double(first) / signal.fps...Double(last) / signal.fps,
                               barPath: Self.barPath(trajectory, frames: first...last, frameSize: frameSize))
        }
        progress(1)
        return .done(AnalysisResult(sets: sets, trackingConfidence: confidence, scaleAdjusted: calibration.adjusted,
                                    notes: notes, fps: signal.fps, frameSize: frameSize))
    }

    /// The plate around a point the user tapped on frame `frameIndex` (analysis-frame pixels, 540 px wide),
    /// expected to be about `radiusGuess` pixels in radius.
    public func seed(forTap tap: CGPoint, radiusGuess: Double, frameIndex: Int, in url: URL) async throws -> PlateSeed? {
        let reader = try await VideoFrameReader(url: url)
        guard let frame = try reader.frames(in: frameIndex..<frameIndex + 1).first else { return nil }
        return PlateFitter.seed(in: frame, tap: tap, radiusGuess: radiusGuess)
    }

    /// The upright colour frame shown when asking the user to tap the plate.
    public func image(at frameIndex: Int, in url: URL) async throws -> CGImage {
        try await VideoFrameReader(url: url).color(at: frameIndex)
    }

    /// The plate disappeared right after the seed: the tap or the seed missed it.
    private static func isSeedLost(_ trajectory: Trajectory, seed: PlateSeed) -> Bool {
        let after = (seed.frameIndex + 1)..<min(trajectory.points.count, seed.frameIndex + 1 + Int(seedCheckSeconds * trajectory.fps))
        guard !after.isEmpty else { return false }
        return Double(trajectory.points[after].compactMap { $0 }.count) / Double(after.count) < minSeedCoverage
    }

    private static func barPath(_ trajectory: Trajectory, frames: ClosedRange<Int>, frameSize: CGSize) -> [BarPathSample] {
        let margin = Int(barPathMarginSeconds * trajectory.fps)
        let position = barPosition(trajectory)
        let span = max(0, frames.lowerBound - margin)...min(trajectory.points.count - 1, frames.upperBound + margin)
        return Swift.stride(from: span.lowerBound, through: span.upperBound, by: barPathStride).compactMap { index in
            position(index).map {
                BarPathSample(time: Double(index) / trajectory.fps,
                              x: min(1, max(0, $0.x / frameSize.width)), y: min(1, max(0, $0.y / frameSize.height)))
            }
        }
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
        var candidates: [PlateCandidate] = []
        let stride = max(1, sample.count / Self.detectionImages)
        for frame in Swift.stride(from: 0, to: sample.count, by: stride).map({ sample[$0] }) {
            // Detection is best effort: a failing Vision request leaves the user to tap the plate.
            let color = try? await reader.color(at: frame.index)
            candidates += (try? finder.candidates(in: frame, color: color)) ?? []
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

    private static func body(of rep: RepPhases, poses: [PoseFrame], signal: BarSignal, frameCount: Int, frameSize: CGSize) -> [BodyFrame] {
        let window = BodyTrack.frames(for: rep, lockout: PoseCriteria.lockoutFrame(rep, in: signal), fps: signal.fps, frameCount: frameCount)
        guard let first = window.first, let last = window.last else { return [] }
        return poses.filter { (first...last).contains($0.frameIndex) }
            .map { BodyFrame($0, time: Double($0.frameIndex) / signal.fps, frameSize: frameSize) }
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
