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
public enum PlateTracker {
    static let verticalSearch = 0.6
    static let horizontalSearch = 0.12
    static let minScore: Float = 0.4
    static let reacquireScore: Float = 0.6
    static let refreshScore: Float = 0.85
    static let refreshWeight: Float = 0.05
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

    struct State {
        let radius: Double
        let frameWidth: Int
        private let verticalSearch: Double
        private let seedTemplate: GrayPatch
        private let seedPosition: CGPoint
        private var template: GrayPatch
        private var coarseTemplate: GrayPatch
        private let offset: CGPoint
        private var position: CGPoint
        private var lost = 0
        private var isSeedFrame = true

        init?(seed: PlateSeed, frame: GrayFrame, verticalSearch: Double) {
            let half = Int(seed.radius * 1.05)
            let x0 = max(0, Int(seed.center.x) - half), y0 = max(0, Int(seed.center.y) - half)
            let x1 = min(frame.width, Int(seed.center.x) + half), y1 = min(frame.height, Int(seed.center.y) + half)
            guard let patch = GrayPatch(frame: frame, x: x0, y: y0, width: x1 - x0, height: y1 - y0) else { return nil }
            radius = seed.radius
            self.verticalSearch = verticalSearch
            frameWidth = frame.width
            seedTemplate = patch
            seedPosition = seed.center
            template = patch
            coarseTemplate = patch.downsampled(by: PlateTracker.coarseFactor)
            offset = CGPoint(x: seed.center.x - Double(x0), y: seed.center.y - Double(y0))
            position = seed.center
        }

        /// The same tracker, reset to the seed, for the backward pass.
        func restarted() -> State {
            var copy = self
            copy.template = seedTemplate
            copy.coarseTemplate = seedTemplate.downsampled(by: PlateTracker.coarseFactor)
            copy.position = seedPosition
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
            let required = lost > 0 ? PlateTracker.reacquireScore : PlateTracker.minScore
            guard let match = locate(in: frame), match.score >= required else {
                lost += 1
                return nil
            }
            lost = 0
            position = match.center
            if match.score > PlateTracker.refreshScore,
               let patch = GrayPatch(frame: frame, x: Int((match.center.x - offset.x).rounded()),
                                     y: Int((match.center.y - offset.y).rounded()), width: template.width, height: template.height) {
                template = template.blended(with: patch, weight: PlateTracker.refreshWeight)
                coarseTemplate = template.downsampled(by: PlateTracker.coarseFactor)
            }
            return TrackedPoint(x: match.center.x, y: match.center.y, score: Double(match.score))
        }

        /// Coarse search on a 4× smaller image, then a sub-pixel refinement at full resolution.
        private func locate(in frame: GrayFrame) -> (center: CGPoint, score: Float)? {
            let factor = PlateTracker.coarseFactor
            let searchX = Int(radius * PlateTracker.horizontalSearch)
            let searchY = Int(radius * verticalSearch)
            let left = Int(position.x - offset.x) - searchX
            let top = Int(position.y - offset.y) - searchY
            let x0 = max(0, left), y0 = max(0, top)
            let x1 = min(frame.width, left + template.width + 2 * searchX)
            let y1 = min(frame.height, top + template.height + 2 * searchY)
            guard let window = GrayPatch(frame: frame, x: x0, y: y0, width: x1 - x0, height: y1 - y0),
                  let coarse = TemplateMatcher.scoreMap(template: coarseTemplate, in: window.downsampled(by: factor)) else { return nil }
            let guess = coarse.best
            let margin = PlateTracker.fineMargin + factor
            let fx = max(0, x0 + guess.x * factor - margin), fy = max(0, y0 + guess.y * factor - margin)
            let fw = min(frame.width - fx, template.width + 2 * margin)
            let fh = min(frame.height - fy, template.height + 2 * margin)
            guard let fine = GrayPatch(frame: frame, x: fx, y: fy, width: fw, height: fh),
                  let map = TemplateMatcher.scoreMap(template: template, in: fine) else { return nil }
            let best = map.best
            let peak = map.refined(best.x, best.y)
            return (CGPoint(x: Double(fx) + peak.x + offset.x, y: Double(fy) + peak.y + offset.y), best.score)
        }
    }
}
