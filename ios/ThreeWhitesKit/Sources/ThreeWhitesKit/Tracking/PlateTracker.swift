import CoreGraphics
import Foundation

public struct PlateSeed: Equatable, Sendable {
    public let frameIndex: Int
    public let center: CGPoint
    public let radius: Double

    public init(frameIndex: Int, center: CGPoint, radius: Double) {
        self.frameIndex = frameIndex
        self.center = center
        self.radius = radius
    }
}

/// Follows one plate through the video in both directions from the seed frame.
/// Two looks of the plate are matched in every frame and the more convincing one wins: a snapshot of the seed
/// (exact for a plate seen at an angle that does not turn, as in a bench press) and its appearance averaged over every
/// rotation (kept when the bar rolls in the hands and the lettering turns, as in a deadlift pull).
public enum PlateTracker {
    static let verticalSearch = 0.6
    static let horizontalSearch = 0.12
    static let minScore: Float = 0.4
    static let reacquireScore: Float = 0.6
    static let minRotationFreeScore: Float = 0.4
    static let refreshScore: Float = 0.85
    static let trustedSnapshotScore: Float = 0.75
    static let maxRotationFreeJump = 0.2
    static let refreshWeight: Float = 0.05
    static let maskRadius = 0.98
    static let coarseFactor = 4
    static let fineMargin = 3
    static let backwardChunk = 120

    static let cancellationCheckFrames = 120

    /// `isCancelled` is polled every few seconds of video; a cancelled run throws `CancellationError`.
    public static func track(source: FrameSource, seed: PlateSeed,
                             isCancelled: () -> Bool = { false }) throws -> Trajectory {
        try track(source: source, seed: seed, verticalSearch: verticalSearch, isCancelled: isCancelled)
    }

    static func track(source: FrameSource, seed: PlateSeed, verticalSearch: Double,
                      isCancelled: () -> Bool = { false }) throws -> Trajectory {
        var points = [TrackedPoint?](repeating: nil, count: source.frameCount)
        var forward: State?
        try source.read(range: seed.frameIndex..<source.frameCount) { frame in
            if frame.index.isMultiple(of: cancellationCheckFrames), isCancelled() { throw CancellationError() }
            guard frame.index < points.count else { return }
            if forward == nil { forward = State(seed: seed, frame: frame, verticalSearch: verticalSearch) }
            points[frame.index] = forward?.step(frame)
        }
        guard let initial = forward else {
            return Trajectory(fps: source.fps, frameWidth: 0, plateRadiusPx: seed.radius, points: points)
        }
        var backward = initial.restarted()
        var upper = seed.frameIndex
        while upper > 0 {
            let lower = max(0, upper - backwardChunk)
            var chunk: [GrayFrame] = []
            if isCancelled() { throw CancellationError() }
            try source.read(range: lower..<upper) { chunk.append($0) }
            for frame in chunk.reversed() { points[frame.index] = backward.step(frame) }
            upper = lower
        }
        return Trajectory(fps: source.fps, frameWidth: initial.frameWidth, plateRadiusPx: seed.radius, points: points)
    }

    /// One way of recognising the plate: what to match, which pixels count, and the seed's own score to compare with.
    struct Look {
        var template: GrayPatch
        let weights: GrayPatch
        var coarseTemplate: GrayPatch
        let coarseWeights: GrayPatch
        let reference: Float
        let minScore: Float
        let reacquireScore: Float

        init?(template: GrayPatch, weights: GrayPatch, seedPatch: GrayPatch, minScore: Float, reacquireScore: Float) {
            guard let own = TemplateMatcher.scoreMap(template: template, weights: weights, in: seedPatch)?.best.score, own > 0 else { return nil }
            self.template = template
            self.weights = weights
            coarseTemplate = template.downsampled(by: PlateTracker.coarseFactor)
            coarseWeights = weights.downsampled(by: PlateTracker.coarseFactor)
            reference = own
            self.minScore = minScore
            self.reacquireScore = reacquireScore
        }

        /// How far the match clears the bar it has to pass; negative when it does not.
        func margin(_ score: Float, lost: Bool) -> Float {
            score - (lost ? reacquireScore : minScore)
        }
    }

    struct State {
        let radius: Double
        let frameWidth: Int
        private let verticalSearch: Double
        private let seedSnapshot: GrayPatch
        private var snapshot: Look
        private let rotationFree: Look
        private let seedPosition: CGPoint
        private let offset: CGPoint
        private var position: CGPoint
        private var velocity: CGPoint = .zero
        private var lost = 0
        private var isSeedFrame = true

        init?(seed: PlateSeed, frame: GrayFrame, verticalSearch: Double) {
            let half = Int(seed.radius * 1.05)
            let x0 = max(0, Int(seed.center.x) - half), y0 = max(0, Int(seed.center.y) - half)
            let x1 = min(frame.width, Int(seed.center.x) + half), y1 = min(frame.height, Int(seed.center.y) + half)
            guard let patch = GrayPatch(frame: frame, x: x0, y: y0, width: x1 - x0, height: y1 - y0) else { return nil }
            let offset = CGPoint(x: seed.center.x - Double(x0), y: seed.center.y - Double(y0))
            let averaged = patch.radiallyAveraged(center: offset, radius: seed.radius * PlateTracker.maskRadius)
            guard let snapshot = Look(template: patch, weights: patch.everyPixel, seedPatch: patch,
                                      minScore: PlateTracker.minScore, reacquireScore: PlateTracker.reacquireScore),
                  let rotationFree = Look(template: averaged.template, weights: averaged.weights, seedPatch: patch,
                                          minScore: PlateTracker.minRotationFreeScore,
                                          reacquireScore: .infinity) else { return nil }
            radius = seed.radius
            self.verticalSearch = verticalSearch
            frameWidth = frame.width
            seedSnapshot = patch
            self.snapshot = snapshot
            self.rotationFree = rotationFree
            seedPosition = seed.center
            self.offset = offset
            position = seed.center
        }

        /// The same tracker, reset to the seed, for the backward pass.
        func restarted() -> State {
            var copy = self
            copy.snapshot.template = seedSnapshot
            copy.snapshot.coarseTemplate = seedSnapshot.downsampled(by: PlateTracker.coarseFactor)
            copy.position = seedPosition
            copy.velocity = .zero
            copy.lost = 0
            copy.isSeedFrame = false
            return copy
        }

        mutating func step(_ frame: GrayFrame) -> TrackedPoint? {
            if isSeedFrame {
                isSeedFrame = false
                return TrackedPoint(x: position.x, y: position.y, score: 1)
            }
            // Once lost, a weak look-alike must not pull the tracker away: only a clear match picks the plate up again.
            let matches = [(snapshot, true), (rotationFree, false)].compactMap { look, isSnapshot in
                locate(look, in: frame).map { (center: $0.center, score: min(1, $0.score / look.reference),
                                               margin: look.margin(min(1, $0.score / look.reference), lost: lost > 0),
                                               isSnapshot: isSnapshot) }
            }
            // A plate that still looks like its snapshot is followed by it. The rotation-free look only carries a live track
            // through a turn, and only where the plate's motion says it should be: on its own it would take any round
            // thing in a gym (stored plates) for the plate. A fast plate may stop at once (the bar meeting the floor),
            // a still one cannot jump.
            let predicted = CGPoint(x: position.x + velocity.x, y: position.y + velocity.y)
            let allowance = PlateTracker.maxRotationFreeJump * radius + hypot(velocity.x, velocity.y)
            let usable = matches.filter { match in
                match.isSnapshot || (lost == 0 && hypot(match.center.x - predicted.x, match.center.y - predicted.y) <= allowance)
            }
            let trusted = usable.first { $0.isSnapshot && $0.score >= PlateTracker.trustedSnapshotScore }
            guard let best = trusted ?? usable.max(by: { $0.margin < $1.margin }), best.margin >= 0 else {
                lost += 1
                velocity = .zero
                return nil
            }
            velocity = lost == 0 ? CGPoint(x: best.center.x - position.x, y: best.center.y - position.y) : .zero
            lost = 0
            position = best.center
            if best.isSnapshot, best.score > PlateTracker.refreshScore,
               let patch = GrayPatch(frame: frame, x: Int((best.center.x - offset.x).rounded()),
                                     y: Int((best.center.y - offset.y).rounded()),
                                     width: snapshot.template.width, height: snapshot.template.height) {
                snapshot.template = snapshot.template.blended(with: patch, weight: PlateTracker.refreshWeight)
                snapshot.coarseTemplate = snapshot.template.downsampled(by: PlateTracker.coarseFactor)
            }
            return TrackedPoint(x: best.center.x, y: best.center.y, score: Double(best.score))
        }

        /// Coarse search on a 4× smaller image, then a sub-pixel refinement at full resolution.
        private func locate(_ look: Look, in frame: GrayFrame) -> (center: CGPoint, score: Float)? {
            let factor = PlateTracker.coarseFactor
            let searchX = Int(radius * PlateTracker.horizontalSearch)
            let searchY = Int(radius * verticalSearch)
            let left = Int(position.x - offset.x) - searchX
            let top = Int(position.y - offset.y) - searchY
            let x0 = max(0, left), y0 = max(0, top)
            let x1 = min(frame.width, left + look.template.width + 2 * searchX)
            let y1 = min(frame.height, top + look.template.height + 2 * searchY)
            guard let window = GrayPatch(frame: frame, x: x0, y: y0, width: x1 - x0, height: y1 - y0),
                  let coarse = TemplateMatcher.scoreMap(template: look.coarseTemplate, weights: look.coarseWeights, in: window.downsampled(by: factor)) else { return nil }
            let guess = coarse.best
            let margin = PlateTracker.fineMargin + factor
            let fx = max(0, x0 + guess.x * factor - margin), fy = max(0, y0 + guess.y * factor - margin)
            let fw = min(frame.width - fx, look.template.width + 2 * margin)
            let fh = min(frame.height - fy, look.template.height + 2 * margin)
            guard let fine = GrayPatch(frame: frame, x: fx, y: fy, width: fw, height: fh),
                  let map = TemplateMatcher.scoreMap(template: look.template, weights: look.weights, in: fine) else { return nil }
            let best = map.best
            let peak = map.refined(best.x, best.y)
            return (CGPoint(x: Double(fx) + peak.x + offset.x, y: Double(fy) + peak.y + offset.y), best.score)
        }
    }
}
