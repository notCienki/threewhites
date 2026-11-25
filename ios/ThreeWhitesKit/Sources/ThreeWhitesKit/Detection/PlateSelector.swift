import CoreGraphics
import Foundation

public enum PlateSelection: Equatable, Sendable {
    case found(PlateSeed, confidence: Double)
    case needsTap(frameIndex: Int)
}

/// Picks the plate on the barbell among round shapes: the one that moves up and down the most
/// while staying trackable. Asks for a tap when no candidate is convincing.
public enum PlateSelector {
    static let minMotionDiameters = 0.35
    static let minConfirmation = 0.3
    static let minConfidence = 0.6
    static let maxCandidates = 16
    static let sampleVerticalSearch = 1.5

    /// `frames` is a short sample of the video (a few seconds, a few frames per second is enough).
    public static func select(candidates: [PlateCandidate], frames: [GrayFrame]) -> PlateSelection {
        let sample = SampledFrames(frames: frames)
        let scored = distinct(candidates)
            .prefix(maxCandidates)
            .compactMap { evaluate($0, in: sample) }
            .filter { $0.motion >= minMotionDiameters && $0.confirmation >= minConfirmation }
            .sorted { $0.score > $1.score }
        guard let best = scored.first else { return .needsTap(frameIndex: tapFrame(candidates, frames)) }
        let rival = scored.dropFirst().first { !$0.movesWith(best) }
        let dominance = rival.map { 1 - $0.score / best.score } ?? 1
        let confidence = best.coverage * best.confirmation * dominance
        guard confidence >= minConfidence else { return .needsTap(frameIndex: tapFrame(candidates, frames)) }
        let seed = PlateSeed(frameIndex: best.candidate.frameIndex, center: best.candidate.center, radius: best.candidate.radius)
        return .found(seed, confidence: confidence)
    }

    /// One candidate per place: a shape found again at the same spot in another frame adds nothing to track.
    static func distinct(_ candidates: [PlateCandidate]) -> [PlateCandidate] {
        var kept: [PlateCandidate] = []
        for candidate in candidates.sorted(by: { $0.ellipseFit * $0.radius > $1.ellipseFit * $1.radius })
        where kept.allSatisfy({ hypot($0.center.x - candidate.center.x, $0.center.y - candidate.center.y) > 0.25 * $0.radius }) {
            kept.append(candidate)
        }
        return kept
    }

    private static func evaluate(_ candidate: PlateCandidate, in sample: SampledFrames) -> Evaluation? {
        guard let local = sample.position(of: candidate.frameIndex),
              let trajectory = try? PlateTracker.track(
                  source: sample, seed: PlateSeed(frameIndex: local, center: candidate.center, radius: candidate.radius),
                  verticalSearch: sampleVerticalSearch) else { return nil }
        let tracked = trajectory.points.compactMap { $0 }
        guard let low = tracked.map(\.y).min(), let high = tracked.map(\.y).max(), !tracked.isEmpty else { return nil }
        return Evaluation(candidate: candidate, ys: trajectory.points.map { $0?.y },
                          motion: (high - low) / (2 * candidate.radius),
                          coverage: Double(tracked.count) / Double(trajectory.points.count),
                          confirmation: tracked.map(\.score).reduce(0, +) / Double(tracked.count))
    }

    private static func tapFrame(_ candidates: [PlateCandidate], _ frames: [GrayFrame]) -> Int {
        let counts = Dictionary(grouping: candidates, by: \.frameIndex).mapValues(\.count)
        if let busiest = counts.max(by: { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }) {
            return busiest.key
        }
        return frames.isEmpty ? 0 : frames[frames.count / 2].index
    }

    struct Evaluation {
        let candidate: PlateCandidate
        let ys: [Double?]
        let motion: Double
        let coverage: Double
        let confirmation: Double

        var score: Double { motion * coverage * confirmation * candidate.radius.squareRoot() }

        /// Plates on the same barbell move together.
        func movesWith(_ other: Evaluation) -> Bool {
            let pairs = zip(ys, other.ys).compactMap { a, b in a.flatMap { a in b.map { (a, $0) } } }
            guard let first = pairs.first else { return false }
            return pairs.allSatisfy { abs(($0.0 - first.0) - ($0.1 - first.1)) < candidate.radius }
        }
    }
}

/// A sparse sample of video frames re-indexed from zero so the tracker can walk through it.
struct SampledFrames: FrameSource {
    let frames: [GrayFrame]

    var frameCount: Int { frames.count }
    var fps: Double { frames.count > 1 ? Double(frames.count - 1) / max(1e-6, frames[frames.count - 1].time - frames[0].time) : 1 }

    func position(of frameIndex: Int) -> Int? {
        frames.firstIndex { $0.index == frameIndex }
    }

    func read(range: Range<Int>?, _ body: (GrayFrame) throws -> Void) throws {
        let indices = range.map { $0.clamped(to: frames.indices) } ?? frames.indices
        for local in indices {
            let frame = frames[local]
            try body(GrayFrame(index: local, time: frame.time, width: frame.width, height: frame.height, pixels: frame.pixels))
        }
    }
}
