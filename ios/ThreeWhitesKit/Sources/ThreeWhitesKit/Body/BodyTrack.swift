import CoreGraphics

/// A point normalised to the analysed frame (0...1, y down).
public struct BodyPoint: Codable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The lifter's body at one moment of the video; only parts found with enough confidence.
public struct BodyFrame: Codable, Equatable, Sendable {
    public let time: Double
    public let parts: [BodyPart: BodyPoint]

    public init(time: Double, parts: [BodyPart: BodyPoint]) {
        self.time = time
        self.parts = parts
    }

    init(_ pose: PoseFrame, time: Double, frameSize: CGSize) {
        var parts: [BodyPart: BodyPoint] = [:]
        for part in BodyPart.allCases {
            guard let point = pose.point(part) else { continue }
            parts[part] = BodyPoint(x: point.x / frameSize.width, y: point.y / frameSize.height)
        }
        self.init(time: time, parts: parts)
    }
}

public enum BodyTrack {
    static let marginSeconds = 0.5
    static let samplesPerSecond = 15.0

    /// Frames sampled for the body: the whole rep, through the lockout, with the same margin the video is shown with.
    static func frames(for rep: RepPhases, lockout: Int, fps: Double, frameCount: Int) -> [Int] {
        let margin = Int((marginSeconds * fps).rounded())
        let step = max(1, Int((fps / samplesPerSecond).rounded()))
        let first = max(0, rep.start - margin)
        let last = min(frameCount - 1, max(rep.end, lockout) + margin)
        guard first <= last else { return [] }
        return Array(stride(from: first, through: last, by: step))
    }

    static let nearestSeconds = 0.1

    /// The body at `time` of the video, for drawing while it plays: parts seen on both sides of `time` move
    /// smoothly between the samples; a part seen on one side only is shown when that sample is close.
    public static func frame(at time: Double, in frames: [BodyFrame]) -> BodyFrame? {
        let after = frames.firstIndex { $0.time >= time }
        let next = after.map { frames[$0] }
        let previous = (after ?? frames.count) > 0 ? frames[(after ?? frames.count) - 1] : nil
        var parts: [BodyPart: BodyPoint] = [:]
        for part in BodyPart.allCases {
            let a = previous.flatMap { frame in frame.parts[part].map { (frame.time, $0) } }
            let b = next.flatMap { frame in frame.parts[part].map { (frame.time, $0) } }
            if let a, let b, b.0 - a.0 <= BodyAngles.maxGapSeconds {
                let t = b.0 > a.0 ? (time - a.0) / (b.0 - a.0) : 0
                parts[part] = BodyPoint(x: a.1.x + (b.1.x - a.1.x) * t, y: a.1.y + (b.1.y - a.1.y) * t)
            } else if let nearest = [a, b].compactMap({ $0 }).filter({ abs($0.0 - time) <= nearestSeconds })
                .min(by: { abs($0.0 - time) < abs($1.0 - time) }) {
                parts[part] = nearest.1
            }
        }
        return parts.isEmpty ? nil : BodyFrame(time: time, parts: parts)
    }
}
