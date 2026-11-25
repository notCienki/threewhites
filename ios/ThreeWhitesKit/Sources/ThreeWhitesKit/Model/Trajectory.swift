import Foundation

public struct TrackedPoint: Equatable, Sendable {
    public let x: Double
    public let y: Double
    public let score: Double

    public init(x: Double, y: Double, score: Double) {
        self.x = x
        self.y = y
        self.score = score
    }
}

/// Plate centre per video frame in analysis-frame pixels; `nil` where the plate was not tracked.
public struct Trajectory: Equatable, Sendable {
    public let fps: Double
    public let frameWidth: Int
    public let plateRadiusPx: Double
    public let points: [TrackedPoint?]

    public init(fps: Double, frameWidth: Int, plateRadiusPx: Double, points: [TrackedPoint?]) {
        self.fps = fps
        self.frameWidth = frameWidth
        self.plateRadiusPx = plateRadiusPx
        self.points = points
    }
}
